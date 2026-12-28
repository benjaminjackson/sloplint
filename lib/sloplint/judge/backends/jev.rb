# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"
require "json"
require_relative "../secret"

module Sloplint
  module Judge
    module Backends
      # Jev, TypeSafe's System One model. The rule's question shape is Jev's,
      # so questions pass through verbatim.
      class Jev
        DEFAULT_URL = "https://api.typesafe.ai/v1/systemone"
        DEFAULT_MODEL = "jev-latest"
        # The environment variable, and the keychain account, this backend's
        # key lives under. Another backend declares its own, so two keys are
        # two items.
        KEY = "TYPESAFE_API_KEY"

        # How many times one request is sent before its failure is the run's.
        # A retry is safe because the failed request gave no answer, so there
        # is nothing for the new one to disagree with. But a request that timed
        # out or reset after it was sent may already be billed, so a retry can
        # cost a second request.
        TRIES = 5
        # Too many requests, and a server briefly down: both say try later.
        # 502 and 504 are a gateway saying the server is briefly unreachable
        # or overloaded, like 503; the API sheds load with 5xx under traffic.
        # Every other status is an answer, and asking again gets it again.
        RETRY_STATUSES = %w[429 502 503 504].freeze
        # A connection that failed to open or broke mid-request. A run of
        # thousands of requests meets a reset now and then, and one reset
        # used to end the run and drop every answer collected. Left off on
        # purpose, because each fails the same way on every try: a host that
        # does not resolve, an SSL error (a certificate that fails to verify
        # is one), and a reply that is not HTTP or not the JSON Jev documents.
        TRANSIENT = [Errno::ECONNRESET, Errno::ECONNREFUSED, Errno::EPIPE, Errno::ETIMEDOUT, EOFError,
                     Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout].freeze

        # key: nil means look it up (environment, then keychain; see Secret).
        # wait: how to pause between tries; specs pass one that does not sleep.
        def initialize(url: ENV.fetch("SYSTEMONE_URL", DEFAULT_URL),
                       model: ENV.fetch("SYSTEMONE_MODEL", DEFAULT_MODEL),
                       key: nil, wait: ->(seconds) { sleep seconds })
          # The URL first: reading the key means the environment and then a
          # keychain subprocess, which can sit for fifteen seconds on a
          # dialog nobody can see, and a run that is about to be refused for
          # its URL has no business pulling the secret out of the keychain.
          @url = self.class.https!(url)
          @proxy = self.class.proxy_for(@url)
          key ||= Secret.fetch(KEY)&.first
          raise ArgumentError, Secret.missing(KEY) if key.nil? || key.empty?

          @model = model
          @key = key
          @wait = wait
        end

        # The name a run would report, without building the backend or
        # reading the key, so a run that asks nothing still names the model
        # the way a run that asks something does.
        def self.model_name = ENV.fetch("SYSTEMONE_MODEL", DEFAULT_MODEL)

        # The endpoint settings, checked without building the backend or
        # reading the key; `status` prints what this returns.
        def self.configured!
          https!(ENV.fetch("SYSTEMONE_URL", DEFAULT_URL))
          "model #{model_name}"
        end

        # Case-insensitive, because a DNS name is: API.TypeSafe.ai is the
        # same host as api.typesafe.ai, and URI hands back the host as it was
        # written. The scheme needs no such care -- URI lowercases that one.
        HOST = /\A(?:.+\.)?typesafe\.ai\z/i

        # The key and the whole document go to this URL, so it is https and
        # a TypeSafe host or nothing. The host pin is what keeps an injected
        # `SYSTEMONE_URL=https://attacker.example sloplint check --judge` from
        # being a valid way to run the sanctioned command.
        def self.https!(url)
          # URI raises its own error class, which the commands do not catch:
          # a misspelt SYSTEMONE_URL would end `status` with a backtrace
          # instead of the usage error every other bad setting gets.
          uri = begin
            URI(url)
          rescue URI::InvalidURIError
            raise ArgumentError, "SYSTEMONE_URL is not a URL: #{url.inspect}"
          end
          raise ArgumentError, "SYSTEMONE_URL must be https, got #{uri.scheme.inspect}" unless uri.scheme == "https"
          raise ArgumentError, "SYSTEMONE_URL must be a typesafe.ai host, got #{uri.host.inspect}" unless uri.host.to_s.match?(HOST)
          raise ArgumentError, "SYSTEMONE_URL needs a path, for example #{DEFAULT_URL}" if uri.path.empty?

          uri
        end

        # Net::HTTP's own lookup builds an http:// URI for the endpoint and so
        # reads only http_proxy: behind an https_proxy-only setup the key went
        # around the proxy, not through it. So look up https_proxy first, then
        # http_proxy as Net::HTTP always did, both honouring no_proxy. The
        # rest is what Net::HTTP's lookup does and a hand-built one has to
        # repeat: hostname (an IPv6 address without its brackets) and the
        # credentials unescaped. Returns Net::HTTP.new's four proxy
        # arguments; all nil means connect direct, and a nil address passed
        # explicitly stops Net::HTTP from looking again.
        def self.proxy_for(url, env = ENV)
          proxy = url.find_proxy(env) || URI::HTTP.build(host: url.host, port: url.port).find_proxy(env)
          return [nil, nil, nil, nil] unless proxy
          # "proxy.corp:3128" parses, as a scheme with no host, and a nil
          # address would quietly mean no proxy at all.
          raise ArgumentError, "the proxy setting has no host; write it as http://host:port" if proxy.hostname.to_s.empty?

          [proxy.hostname, proxy.port, unescape(proxy.user), unescape(proxy.password)]
        rescue URI::Error
          # Not quoted back: the setting can hold a password.
          raise ArgumentError, "the proxy setting (https_proxy or http_proxy) is not a URL"
        end

        def self.unescape(part) = part && URI.decode_uri_component(part)
        private_class_method :unescape

        # Jev's response carries token counts and no price. TypeSafe's public
        # price is $42 per billion input tokens; output tokens are free. So
        # the cost is the input tokens times this, exactly, not an estimate.
        # ponytail: one constant, not a config; move to an env var when the
        # price moves.
        USD_PER_INPUT_TOKEN = 42.0 / 1_000_000_000

        def name = @model

        # Dollars for a summed usage Hash. Output tokens cost nothing. On the
        # class as well, because the run that asks nothing has no built
        # backend to ask and still prints a price.
        def self.cost_usd(usage) = usage.fetch("input_tokens", 0) * USD_PER_INPUT_TOKEN
        def cost_usd(usage) = self.class.cost_usd(usage)

        def ask(state, questions)
          res = post(JSON.generate({ "state" => state, "model" => @model, "questions" => questions }))
          raise BackendError, "#{@url.host} returned #{res.code}: #{res.body.to_s[0, 200]}" unless res.code == "200"

          body = JSON.parse(res.body)
          # A body of [] or null reads as an answer until something is asked
          # of it. Said here, it is a malformed body like any other; left to
          # the reads below it would be a TypeError, which is a bug's class.
          malformed!("the body is #{body.class}, not a Hash") unless body.is_a?(Hash)

          usage = body["usage"].is_a?(Hash) ? body["usage"] : {}
          answers = body.fetch("answers")
          malformed!("answers is #{answers.class}, not a Hash keyed by question") unless answers.is_a?(Hash)
          questions.to_h do |qname, q|
            a = answers.fetch(qname) { raise KeyError, "no answer for #{qname}" }
            malformed!("the answer for #{qname} is #{a.class}, not a Hash") unless a.is_a?(Hash)
            type = q.fetch("type")
            probs = normalise(type, type == "noul" ? a.fetch("noul") : a.fetch("probabilities"), q)
            [qname, Answer.new(type: type, probabilities: probs, confidence: confidence_for(a, type, probs), usage: usage)]
          end
        # Transport errors, and a body missing a key Jev documents, are one
        # thing to the caller: the backend did not answer. Exit 3, not a
        # backtrace. A body of the wrong shape raises BackendError where it is
        # read, so this list stays off our own code: a bug in normalise is a
        # bug, and it gets to raise like one.
        # Net::HTTPBadResponse and Net::HTTPHeaderSyntaxError are named one by
        # one because they descend from StandardError and not from
        # Net::ProtocolError: a proxy that answers with something that is not
        # an HTTP status line raises one of them.
        rescue SocketError, IOError, SystemCallError, OpenSSL::SSL::SSLError, Net::ProtocolError,
               Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, Net::OpenTimeout,
               Net::ReadTimeout, Net::WriteTimeout, JSON::ParserError, KeyError => e
          raise BackendError, "#{e.class}: #{e.message}"
        end

        private

        # Sends the request, and sends it again after a connection failure or
        # a 429 or 503, up to TRIES times, waiting longer each time. The last
        # failure is returned or raised as it came, for `ask` to report. Each
        # try opens a new connection, so a reset one is never reused.
        def post(body)
          1.upto(TRIES) do |try|
            res = begin
              http = Net::HTTP.new(@url.host, @url.port, *@proxy)
              http.use_ssl = true
              http.read_timeout = 90
              req = Net::HTTP::Post.new(@url.request_uri, "Content-Type" => "application/json", "Authorization" => "Bearer #{@key}")
              req.body = body
              http.request(req)
            rescue *TRANSIENT
              raise if try == TRIES
            end
            return res if res && (try == TRIES || !RETRY_STATUSES.include?(res.code))

            @wait.call(delay(try, res))
          end
        end

        # Seconds before the next try: what the server's Retry-After asks for,
        # up to a minute, else 2 s doubling each try, with up to a second of
        # jitter so threads that failed together do not retry together.
        def delay(try, res)
          asked = Integer(res["Retry-After"].to_s, 10, exception: false) if res
          return asked.clamp(0, 60) if asked

          2**try + rand
        end

        # Jev returns score probabilities keyed by level index as strings, choice
        # probabilities keyed by option, and a noul as one float under "noul".
        # Anything else in those slots is a malformed body, said so here, which
        # is what lets `ask` rescue only the reads and not our own arithmetic.
        def normalise(type, probs, question)
          case type
          when "score" then scores(probs, question.fetch("criteria").size)
          when "choice"
            malformed!("choice probabilities are #{probs.class}, not a Hash keyed by option") unless probs.is_a?(Hash)

            probs.transform_values { |p| number(p) }
          else
            malformed!("noul is #{probs.class}, not a number") unless probs.is_a?(Numeric)

            probs.to_f
          end
        end

        # One probability per level, in level order. Jev may leave out a level
        # whose probability is zero, so the array is as long as the question's
        # criteria and the gaps are 0.0. Otherwise a short array would slide
        # every level down one and Answer#top would name the wrong criterion.
        def scores(probs, levels)
          malformed!("score probabilities are #{probs.class}, not a Hash keyed by level") unless probs.is_a?(Hash)
          # No level at all is not a level of zero. Filled with zeros the
          # levels would tie, the tie would go to level 0, and level 0 is the
          # one every score rule flags on.
          malformed!("score probabilities for none of the #{levels} levels") if probs.empty?

          out = Array.new(levels, 0.0)
          probs.each do |k, p|
            i = Integer(k.to_s, 10, exception: false)
            malformed!("score probability key #{k.inspect} is not one of the #{levels} levels") unless i&.between?(0, levels - 1)
            out[i] = number(p)
          end
          out
        end

        def number(p) = Float(p, exception: false) || malformed!("#{p.class} is not a probability")

        def malformed!(why) = raise(BackendError, "#{@url.host} returned a malformed body: #{why}")

        # Score and choice answers carry a confidence. A noul does not, so it
        # gets the one thing its answer can defend: distance from the fence,
        # scaled so 0.5 is 0 and 0 or 1 is 1.
        def confidence_for(answer, type, probs)
          # Read like any other number Jev sends: a confidence of {} or [] or
          # true is a malformed body, not a NoMethodError on our own side.
          return number(answer["confidence"]) if answer["confidence"]
          return (probs - 0.5).abs * 2 if type == "noul"

          sorted = (probs.is_a?(Hash) ? probs.values : probs).sort.reverse
          malformed!("an answer with no probabilities at all") if sorted.empty?

          (sorted[0] - (sorted[1] || 0)).clamp(0.0, 1.0)
        end
      end
    end
  end
end

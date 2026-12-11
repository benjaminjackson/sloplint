# frozen_string_literal: true

require "sloplint/engine"
require "sloplint/split"
require_relative "rules"
require_relative "backend"

module Sloplint
  module Judge
    # Runs judge rules over a document and returns sloplint Notes. See
    # docs/JUDGE.md "Rule catalog" for what each unit is asked and "Note" for
    # how the confidence on each note is derived.
    module Engine
      DEFAULT_REGISTER = Sloplint::DEFAULT_REGISTER
      RANK = Sloplint::CONFIDENCE_RANK
      MIN_SENTENCES = 3
      # The most characters of earlier text a sentence request carries. See
      # `earlier_texts` and docs/JUDGE.md "Earlier text".
      EARLIER_CHARS = Split::EARLIER_CHARS

      Result = Data.define(:notes, :usage)

      module_function

      # Scan several [label, text] sources and sum the usage. Writes one line
      # to err naming the backend, the request count and whatever tokens the
      # backend reported; the same numbers go into the JSON output under
      # "judge". Returns a Result.
      def scan_sources(sources, name:, err:, backend: Backend.load, **kwargs)
        usage = Hash.new(0)
        notes = sources.flat_map do |label, text|
          result = scan(text, backend:, path: label, **kwargs)
          result.usage.each { |k, v| usage[k] += v }
          result.notes
        end
        usage = with_cost({ "backend" => backend.name, "requests" => usage.delete("requests") || 0 }.merge(usage), backend)
        err.puts("#{name} #{usage_line(usage)}")
        Result.new(notes:, usage:)
      end

      # The usage of a run with nothing to ask: no question, so no request,
      # so no key. The backend is named and its endpoint checked the way
      # `status` does it, without constructing one, because constructing one
      # reads the key -- a selection that holds no judge rule must run on a
      # machine that has none. The line and the keys are a real run's, cost
      # included, so a reader is not handed a different shape for an empty
      # selection. An unknown backend name raises ArgumentError, as loading
      # one does, and both callers report it as a usage error.
      def nothing_asked(name)
        klass = Backend.klass(name)
        klass.configured!
        with_cost({ "backend" => klass.model_name, "requests" => 0 }, klass)
      end

      # The dollar line, last, when the backend prices its own tokens. Both
      # the commands that print a usage line end with the same number.
      def with_cost(usage, backend)
        usage["cost_usd"] = backend.cost_usd(usage).round(6) if backend.respond_to?(:cost_usd)
        usage
      end

      # "jev-latest, 4 requests, 5200 input_tokens, 252 output_tokens, $0.000218"
      def usage_line(usage)
        usage.map do |k, v|
          case k
          when "backend" then v
          when "cost_usd" then format("$%.6f", v)
          else "#{v} #{k}"
          end
        end.join(", ")
      end

      # text: the source. rules: judge Rules to run. backend: answers `ask`.
      # markdown (on by default): blank code, HTML comments and URLs, and drop the furniture
      # that needs a Markdown reading (front matter, indented code, a lone
      # HTML or code-span line). Headings, quotes, and list items and table
      # cells that are labels drop either way; a list item, table cell or
      # callout that holds a sentence gets the sentence rules, and every heading
      # gets the heading rules, shown with the section under it. min_confidence:
      # drop the answers whose own confidence is below this level (see `noted?`).
      # Each request is asked once.
      def scan(text, rules: RULES, backend: Backend.load, markdown: true, path: "-",
               register: DEFAULT_REGISTER, min_confidence: "low",
               concurrency: ENV.fetch("SLOPLINT_JUDGE_CONCURRENCY", "8").to_i)
        by_unit = rules.group_by(&:unit)
        para_rules = by_unit.fetch(:paragraph, [])
        sent_rules = by_unit.fetch(:sentence, [])
        heading_rules = by_unit.fetch(:heading, [])
        paragraphs = Split.paragraphs(text, markdown:)
        line_starts = Sloplint::Engine.line_starts_for(text)
        usage = Hash.new(0)
        notes = []

        unless para_rules.empty?
          # The gate holds at every --min-confidence. A paragraph rule asks about
          # how a paragraph ends or how it opens, and a paragraph of one or
          # two sentences has no answer to give; the sentence rules already
          # cover those sentences, and each question here is paid for.
          # A list item or a callout is not a paragraph however many
          # sentences it holds: read against gem READMEs, every paragraph
          # question asked of a bullet ("**Multi-threaded**. Each request is
          # served in a separate thread. ...") missed.
          eligible = paragraphs.select { |p| !p.item && p.sentences.size >= MIN_SENTENCES }
          questions = questions_for(para_rules, register)
          states = eligible.map { |p| { "register" => register, "paragraph" => p.asked, "sentence_count" => p.sentences.size } }
          answered = in_parallel(states, concurrency) { |state| backend.ask(state, questions) }
          eligible.zip(answered).each do |p, answers|
            add_usage(usage, answers)
            para_rules.each do |rule|
              note = note_for(rule, answer_for(answers, rule), unit_for(rule, p), text, path, line_starts, min_confidence)
              notes << note if note
            end
          end
        end

        # Sentence rules run on every sentence of every paragraph,
        # at every --min-confidence. A paragraph answer does not
        # decide which sentences are asked: a tell in the middle of a long
        # paragraph that is otherwise fine is asked about like any other.
        unless sent_rules.empty?
          jobs = paragraphs.flat_map { |p| p.sentences.each_index.map { |i| [p, i] } }
          questions = questions_for(sent_rules, register)
          earlier = paragraphs.zip(earlier_texts(paragraphs, text, markdown:)).to_h
          states = jobs.map do |p, i|
            { "register" => register, "earlier" => earlier.fetch(p),
              "paragraph" => { "sentences" => p.sentences.map(&:asked) },
              "target_index" => i, "target" => p.sentences[i].asked }
          end
          answered = in_parallel(states, concurrency) { |state| backend.ask(state, questions) }
          jobs.zip(answered).each do |(p, i), answers|
            add_usage(usage, answers)
            sent_rules.each do |rule|
              note = note_for(rule, answer_for(answers, rule), p.sentences[i], text, path, line_starts, min_confidence)
              notes << note if note
            end
          end
        end

        # Heading rules read each heading with the section under it, in one
        # request per heading. Every heading is asked, and --min-confidence
        # only decides which answers are kept.
        unless heading_rules.empty?
          headings = Split.headings(text, markdown:)
          questions = questions_for(heading_rules, register)
          states = headings.map { |h| { "register" => register, "heading" => h.asked, "level" => h.level, "section" => h.section } }
          answered = in_parallel(states, concurrency) { |state| backend.ask(state, questions) }
          headings.zip(answered).each do |h, answers|
            add_usage(usage, answers)
            heading_rules.each do |rule|
              note = note_for(rule, answer_for(answers, rule), h, text, path, line_starts, min_confidence)
              notes << note if note
            end
          end
        end

        Result.new(notes: notes.sort_by { |n| [n.line, n.column] }, usage: usage)
      end

      # For each paragraph, the text above it under the same heading, as the
      # model is shown it: whole sentences, paragraphs in reading order and
      # separated by a blank line, and an empty string for the first
      # paragraph under a heading or for a list item, a table cell or a
      # callout. A sentence request carries it as
      # "earlier", so a question can ask whether the target says again what
      # the reader was already told. It is bounded to EARLIER_CHARS, filled
      # from the sentence nearest the target backwards, because every
      # sentence request pays for it: on a long section it would otherwise
      # grow with the square of the section. markdown (on by default): read headings from the
      # copy with code blanked, so a "#" comment in a fenced block is not one.
      def earlier_texts(paragraphs, text, markdown: true)
        starts = Split.headings(text, markdown:).map(&:offset)
        section = paragraphs.map { |p| starts.count { |s| s < p.offset } }
        paragraphs.each_index.map do |i|
          # A list item, a table cell or a callout is an entry read on its
          # own, and a reference list repeats its pattern on purpose: read
          # against gem READMEs, a command list's "Resume the program." and a
          # table's "Yes!" read as saying again what the entries above said.
          next "" if paragraphs[i].item

          kept = []
          room = EARLIER_CHARS
          (i - 1).downto(0) do |j|
            break if section[j] != section[i]

            sentences = []
            paragraphs[j].sentences.reverse_each do |s|
              # What joining this sentence adds besides its text: nothing for
              # the first one kept, "\n\n" when it ends a paragraph above one
              # already kept, " " before a later sentence of its own paragraph.
              separator = if !sentences.empty? then 1
                          elsif kept.empty? then 0
                          else 2
                          end
              break if s.asked.length + separator > room

              room -= s.asked.length + separator
              sentences.unshift(s.asked)
            end
            kept.unshift(sentences.join(" ")) unless sentences.empty?
            break if sentences.size < paragraphs[j].sentences.size
          end
          kept.join("\n\n")
        end
      end

      def questions_for(rules, register)
        rules.to_h { |r| [r.id, format_question(r.question, register)] }
      end

      def format_question(question, register)
        question.merge("instructions" => format(question["instructions"], register: register))
      end

      # The sentence a paragraph rule points at, or the paragraph itself.
      def unit_for(rule, paragraph)
        case rule.excerpt
        when :first then paragraph.sentences.first
        when :last then paragraph.sentences.last
        else paragraph
        end
      end

      def flagged?(rule, answer) = answer.top == rule.flag[:level]

      # A backend that answers some questions and not others is a failed
      # request, not a clean one.
      def answer_for(answers, rule) = answer_for_id(answers, rule.id)

      def answer_for_id(answers, id) = answers.fetch(id) { raise BackendError, "no answer for #{id}" }

      # Model confidence to a band. Provisional -- see docs/JUDGE.md "Note".
      def band(confidence)
        if confidence >= 0.7 then "high"
        elsif confidence >= 0.5 then "medium"
        else "low"
        end
      end

      # Whether an answer becomes a note: it flags, and its own confidence
      # band is at min_confidence or above. The rule's confidence is a ceiling
      # on the note's, not a reason to drop it: rules below the level are
      # left out before the run, unless the user named one by id.
      def noted?(rule, answer, min_confidence)
        flagged?(rule, answer) && RANK.fetch(band(answer.confidence)) <= RANK.fetch(min_confidence)
      end

      def note_for(rule, answer, unit, text, path, line_starts, min_confidence)
        return nil unless noted?(rule, answer, min_confidence)

        conf = [rule.confidence, band(answer.confidence)].max_by { |c| RANK[c] }

        line, column = Sloplint::Engine.line_col(text, unit.offset, line_starts:)
        Note.new(
          path: path, line: line, column: column, severity: rule.severity, confidence: conf,
          rule: rule.id, category: rule.category, message: rule.message,
          excerpt: unit.text, context: Sloplint::Engine.context_window(text, unit.offset, unit.offset + unit.length),
          count: nil, rationale: rule.rationale, suggestion: rule.suggestion
        )
      end

      # Every answer in one request carries the same usage; count it once,
      # and count the request. Only the counts are summed: a backend that
      # reports something else under usage, a nested Hash or a note, is not a
      # reason to lose a scan that has already been paid for.
      def add_usage(usage, answers)
        usage["requests"] += 1
        numbers(answers.values.first&.usage).each { |k, v| usage[k] += v.to_i }
      end

      # The counts out of a usage Hash, and nothing else. A backend that
      # answers with a nested Hash or a string in there must not bring down a
      # run whose requests are already paid for, in either of the two commands
      # that print a usage line.
      def numbers(usage) = usage.is_a?(Hash) ? usage.select { |_, v| v.is_a?(Numeric) } : {}

      # Map items through the block on up to `concurrency` threads, keeping
      # order. Items are dealt out round-robin, so 9 items over 8 threads is
      # 2 + 1 + 1 ... and not 8 + 1: slicing into equal chunks leaves a
      # thread with one item and the rest with a full chunk each. Thread#value
      # re-raises whatever a thread raised.
      # ponytail: a static deal, so one slow request delays the rest of its
      # thread's items; a queue if requests stop being uniform.
      def in_parallel(items, concurrency)
        return items.map { |i| yield i } if concurrency <= 1 || items.size <= 1

        n = [concurrency, items.size].min
        out = Array.new(items.size)
        # Every item is a paid request. Once one of them has failed the run
        # ends in a backend failure whatever the rest answer, so no thread
        # starts another request after that, and the threads that were still
        # working stop at their next item instead of draining their deal.
        failed = false
        threads = items.each_with_index.group_by { |_, i| i % n }.map do |_, deal|
          Thread.new do
            Thread.current.report_on_exception = false
            deal.each do |item, i|
              break if failed

              begin
                out[i] = yield item
              rescue StandardError
                failed = true
                raise
              end
            end
          end
        end
        # Every thread is joined before this returns, failure or not. Joining
        # only up to the first raise would leave the threads after it running
        # in a caller that catches the error, each with a request in flight.
        error = nil
        threads.each do |t|
          t.value
        rescue StandardError => e
          error ||= e
        end
        raise error if error

        out
      end
    end
  end
end

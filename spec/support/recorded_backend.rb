# frozen_string_literal: true

require "digest"
require "json"
require_relative "../../lib/sloplint/judge"

# A backend for the judge's fixture spec that replays answers the model gave
# before, so the default run makes no call and needs no key. Built with
# `live:` it records instead: it asks the live backend and keeps each answer.
#
# An answer is keyed on the rule, the fixture and a SHA-256 of the request
# body the live backend would send (state, model, questions with their
# instructions and criteria). Any change to what would be sent misses the
# recording, and a miss raises: the recording is stale. One request can be
# asked two or three times (flags? draws twice and breaks a tie), so each key
# holds its answers in the order they were drawn and replay hands them out in
# that order.
class RecordedBackend
  # Raised when replay has no answer for a request.
  class Stale < StandardError; end

  PATH = File.expand_path("../fixtures/judge-recording.jsonl", __dir__)

  attr_reader :recorded

  # entries: the loaded recording, [rule, fixture, digest] => answers.
  def initialize(rule:, fixture:, entries:, live: nil)
    @rule = rule
    @fixture = fixture
    @entries = entries
    @live = live
    @drawn = Hash.new(0)
    @recorded = Hash.new { |h, k| h[k] = [] }
    @usage = Hash.new(0)
    # The engine asks from up to eight threads at once.
    @lock = Mutex.new
  end

  def name = self.class.model

  # The model the request names, read the way the live backend reads it,
  # without building that backend or reading its key.
  def self.model = Sloplint::Judge::Backend.klass("jev").model_name

  # The digest of the body Jev#ask would post for this request.
  def self.digest(state, questions)
    Digest::SHA256.hexdigest(JSON.generate({ "state" => state, "model" => model, "questions" => questions }))
  end

  def ask(state, questions)
    key = [@rule.id, @fixture, self.class.digest(state, questions)]
    return record(key, state, questions) if @live

    answer = @lock.synchronize do
      index = @drawn[key]
      @drawn[key] += 1
      @entries.fetch(key, [])[index]
    end
    raise Stale, stale_message unless answer

    questions.to_h do |qname, q|
      [qname, Sloplint::Judge::Answer.new(type: q["type"], probabilities: answer["probabilities"], confidence: answer["confidence"])]
    end
  end

  # The input tokens the live backend reported in record mode.
  def usage = @usage

  # Loads the recording: [rule, fixture, digest] => answers in draw order.
  def self.load(path = PATH)
    return {} unless File.exist?(path)

    File.foreach(path, encoding: "UTF-8").to_h do |line|
      entry = JSON.parse(line)
      [[entry["rule"], entry["fixture"], entry["digest"]], entry["answers"]]
    end
  end

  # Writes the recording. Every fixture that ran in this run (`fresh`, keyed
  # like `load`) replaces what was there for it; a fixture that did not run
  # keeps its old lines while it is still a fixture of a rule in `rules`, so
  # re-recording one rule leaves the others alone and a deleted fixture
  # drops out.
  def self.write(fresh, rules, path = PATH)
    ran = fresh.keys.map { |rule, fixture, _digest| [rule, fixture] }.uniq
    current = rules.flat_map { |r| (r.examples_bad + r.examples_ok).map { |ex| [r.id, ex] } }
    kept = load(path).reject { |(rule, fixture, _digest), _| ran.include?([rule, fixture]) || !current.include?([rule, fixture]) }
    lines = kept.merge(fresh).sort_by { |key, _| key }.map do |(rule, fixture, digest), answers|
      JSON.generate({ "rule" => rule, "fixture" => fixture, "digest" => digest, "answers" => answers })
    end
    File.write(path, lines.map { "#{_1}\n" }.join)
  end

  private

  def record(key, state, questions)
    answers = @live.ask(state, questions)
    answer = answers.fetch(@rule.id)
    @lock.synchronize do
      @recorded[key] << { "probabilities" => answer.probabilities, "confidence" => answer.confidence }
      @usage["input_tokens"] += answer.usage.fetch("input_tokens", 0).to_i
    end
    answers
  end

  def stale_message
    "#{@rule.id}: no recorded answer for this request; the recording is stale (the rule's question, " \
      "instructions, criteria, register, model or the text split changed) or the fixture is new. " \
      "Re-record: SLOPLINT_JUDGE=record bundle exec rspec spec/judge/rules_spec.rb -e #{@rule.id}"
  end
end

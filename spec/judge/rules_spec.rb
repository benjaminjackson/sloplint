# frozen_string_literal: true

require_relative "../support/fake_backend"
require_relative "../support/recorded_backend"

RSpec.describe "Sloplint::Judge::RULES" do
  let(:rules) { Sloplint::Judge::RULES }

  it "has unique ids that do not collide with sloplint's ids or categories" do
    ids = rules.map(&:id)
    expect(ids).to eq(ids.uniq)
    taken = Sloplint::RULES.flat_map { |r| [r.id, r.category] }
    expect(ids & taken).to be_empty
    expect(rules.map(&:category).uniq & taken).to be_empty
  end

  # docs/JUDGE.md lists every rule. Nothing regenerates it, so it is asserted
  # against the catalog.
  it "lists every rule in docs/JUDGE.md" do
    doc = File.read(File.expand_path("../../docs/JUDGE.md", __dir__), encoding: "UTF-8")
    rules.each { |r| expect(doc).to include("**#{r.id}**"), "#{r.id} missing from docs/JUDGE.md" }
  end

  it "names the low-confidence rules in docs/JUDGE.md" do
    doc = File.read(File.expand_path("../../docs/JUDGE.md", __dir__), encoding: "UTF-8")
    low = rules.select { |r| r.confidence == "low" }.map { |r| "`#{r.id}`" }
    expect(doc).to include("#{low[0..-2].join(", ")} and #{low[-1]} sit there.")
  end

  Sloplint::Judge::RULES.each do |rule|
    describe rule.id do
      it "is well formed" do
        expect(%i[paragraph sentence heading]).to include(rule.unit)
        expect(%w[error warning info]).to include(rule.severity)
        expect(%w[high medium low]).to include(rule.confidence)
        expect(rule.question["type"]).to eq("score")
        expect(rule.question["criteria"].size).to be >= 2
        expect(rule.question["criteria"]).to all(include("what", "examples"))
        expect(rule.flag[:level]).to be < rule.question["criteria"].size
        expect(rule.examples_bad).not_to be_empty
        expect(rule.examples_ok).not_to be_empty
        expect(rule.rationale).to be_a(String)
      end

      # A heading rule is asked about a heading with its section, so each
      # fixture has to be one heading. A bad fixture has text under it; a
      # clean one may have none, to pin a placeholder heading in a draft.
      if rule.unit == :heading
        it "has fixtures that are one heading, with a section under each bad one (an ok one may have an empty section)" do
          (rule.examples_bad + rule.examples_ok).each do |ex|
            headings = Sloplint::Split.headings(ex)
            expect(headings.size).to eq(1), ex
            expect(headings.first.offset).to eq(0), ex
          end
          rule.examples_bad.each do |ex|
            expect(Sloplint::Split.headings(ex).first.section).not_to be_empty, ex
          end
        end
      end

      it "interpolates without error" do
        expect { format(rule.question["instructions"], register: "x") }.not_to raise_error
      end
    end
  end

  # The fixtures are pins against the model, replayed from
  # spec/fixtures/judge-recording.jsonl by default, so a plain run makes no
  # call and needs no key. SLOPLINT_JUDGE=live asks the model;
  # SLOPLINT_JUDGE=record asks it and rewrites the recording for the
  # fixtures that ran. See docs/JUDGE.md "Fixtures are recorded".
  JUDGE_MODE = ENV.fetch("SLOPLINT_JUDGE", "replay")
  unless %w[replay live record].include?(JUDGE_MODE)
    raise ArgumentError, "SLOPLINT_JUDGE must be live or record, or unset to replay; got #{JUDGE_MODE.inspect}"
  end

  # The backend's own constant, not a copy of the name: a rename there must
  # not turn the fixtures off silently.
  JEV_KEY = Sloplint::Judge::Backend.klass("jev")::KEY
  # Only looked up when the model is asked: replay must not touch the
  # keychain. present? refuses a key with a control character, and this runs
  # at load time: a bad key in the environment must skip the live fixtures,
  # not stop the whole run before a single example.
  KEY_PRESENT = JUDGE_MODE != "replay" && begin
    !Sloplint::Judge::Secret.present?(JEV_KEY).nil?
  rescue ArgumentError
    false
  end
  raise ArgumentError, "SLOPLINT_JUDGE=record needs #{JEV_KEY} in the environment or the keychain" if JUDGE_MODE == "record" && !KEY_PRESENT

  describe "judge fixtures", if: JUDGE_MODE == "replay" || KEY_PRESENT do
    before(:context) do
      @entries = RecordedBackend.load
      @recorded = {}
      @usage = Hash.new(0)
      @live = Sloplint::Judge::Backend.load("jev") unless JUDGE_MODE == "replay"
    end

    after(:context) do
      next unless JUDGE_MODE == "record"

      RecordedBackend.write(@recorded, Sloplint::Judge::RULES)
      cost = Sloplint::Judge::Backend.klass("jev").cost_usd(@usage)
      warn format("judge recording: %d requests, %d input tokens, $%.6f", @usage["requests"], @usage["input_tokens"], cost)
    end

    # The live backend in live mode; otherwise one that replays, or in record
    # mode asks and keeps, this fixture's answers.
    def backend_for(rule, ex)
      return @live if JUDGE_MODE == "live"

      RecordedBackend.new(rule:, fixture: ex, entries: @entries, live: @live)
    end

    # Record mode keeps what this example's backend recorded.
    def keep(backend)
      return unless JUDGE_MODE == "record"

      @recorded.merge!(backend.recorded)
      @usage["requests"] += backend.recorded.values.sum(&:size)
      @usage["input_tokens"] += backend.usage["input_tokens"]
    end

    # The model's usual answer, not one draw of it. script/calibrate puts
    # agreement between two runs at 99 percent for low-confidence answers,
    # so a fixture the model holds at low confidence flips about one run in
    # a hundred, and the suite has enough fixtures that one draw each would
    # flip some fixture in almost every live or record run. Two draws that
    # agree settle it; a third breaks the tie. A fixture the
    # model has wrong still fails: this hides sampling noise, not a wrong
    # pin.
    def flags?(rule, ex, backend)
      draws = Array.new(2) { Sloplint::Judge::Engine.scan(ex, rules: [rule], backend: backend, strict: true).notes.any? { _1.rule == rule.id } }
      return draws.first if draws.uniq.size == 1

      Sloplint::Judge::Engine.scan(ex, rules: [rule], backend: backend, strict: true).notes.any? { _1.rule == rule.id }
    end

    Sloplint::Judge::RULES.each do |rule|
      rule.examples_bad.each do |ex|
        it "#{rule.id} flags: #{ex[0, 60].inspect}" do
          backend = backend_for(rule, ex)
          expect(flags?(rule, ex, backend)).to be(true)
        ensure
          keep(backend)
        end
      end
      rule.examples_ok.each do |ex|
        it "#{rule.id} does not flag: #{ex[0, 60].inspect}" do
          backend = backend_for(rule, ex)
          expect(flags?(rule, ex, backend)).to be(false)
        ensure
          keep(backend)
        end
      end
    end
  end

  it "says when the live fixtures were skipped" do
    skip "SLOPLINT_JUDGE=live and no #{JEV_KEY} in the environment or the keychain: the judge's fixtures were not run against the model" if JUDGE_MODE == "live" && !KEY_PRESENT
  end
end

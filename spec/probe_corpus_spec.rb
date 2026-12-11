# frozen_string_literal: true

require "stringio"
require "tmpdir"
require_relative "support/fake_backend"
load File.expand_path("../script/probe-corpus", __dir__)

# script/probe-corpus against a tiny synthetic corpus: the judge path runs on a stub backend, never a live one.
RSpec.describe ProbeCorpus do
  # Three-sentence paragraphs so the paragraph rules have something to ask about.
  paragraph = "The parser reads the file. It builds a tree. Then it returns the tree.\n\n"

  around do |example|
    Dir.mktmpdir do |dir|
      ProbeCorpus::REGISTERS.each do |register|
        FileUtils.mkdir_p(File.join(dir, register))
        File.write(File.join(dir, register, "a.md"), paragraph * 3)
        File.write(File.join(dir, register, "b.md"), paragraph * 2)
      end
      @corpus = dir
      example.run
    end
  end

  it "runs a judge rule on the stub backend, warns first that it makes paid calls, and prints the cost line" do
    out = StringIO.new
    err = StringIO.new
    backend = FakeBackend.new
    described_class.probe(["wrap-up"], corpus: @corpus, out:, err:, backend:)

    expect(err.string).to match(/wrap-up is a judge rule: this run makes paid calls/)
    expect(backend.calls).not_to be_empty
    expect(out.string).to match(/^judge cost, readmes: fake, \d+ requests/)
    expect(out.string).to match(/^readmes\s+70\s+\d+\s+[\d.]+$/)
    expect(out.string).to match(%r{^  readmes/a\.md:\d+ \[wrap-up\] The parser reads the file\.})
  end

  it "prints the regex table and every hit without asking a backend" do
    out = StringIO.new
    err = StringIO.new
    described_class.probe(["phrase-echo"], corpus: @corpus, out:, err:)

    expect(err.string).to be_empty
    expect(out.string).to match(/^register\s+words\s+hits\s+per 1k$/)
    %w[readmes design reference incidents guidance reports posts].each do |register|
      expect(out.string).to match(/^#{register}\s+70\s+\d+\s+[\d.]+$/)
    end
  end

  it "shows where each source line ends in a hit's passage" do
    lines = ["Install the gem.\n", "- Run the linter.\n", "- Read the report.\n"]
    expect(described_class.passage(lines, 2)).to eq("Install the gem. ⏎ - Run the linter. ⏎ - Read the report.")
    expect(described_class.passage(["\n", "Alone.\n", "\n"], 2)).to eq("Alone.")
  end

  it "keeps Markdown headings, including ones with numbers, colons and dates, when it cleans" do
    text = "## Phase 1: Discovery (Jan - Mar 2024)\n\nThe team interviews users and writes up what it learns.\n"
    expect(described_class.clean(text, :md)).to start_with("## Phase 1: Discovery (Jan - Mar 2024)\n")
  end

  it "drops Liquid tags and outputs from Jekyll pages and keeps their headings" do
    page = "---\ntitle: Example\n---\n# Heading\n\n{% include note.html %}\n" \
           "Read the [guide]({{ site.baseurl }}/guide/) before you start the work.\n"
    cleaned = described_class.clean(page, :jekyll)
    expect(cleaned).to eq("# Heading\n\nRead the guide before you start the work.\n")
  end

  it "removes EveryCRSReport redaction placeholders and keeps the sentence around them" do
    text = "The guide was written by [author name scrubbed], an analyst ([email address scrubbed], [phone number scrubbed])."
    expect(described_class.strip_redactions(text)).to eq("The guide was written by, an analyst.")
  end

  describe "list items" do
    it "keeps short checklist items and bullet items, each on its own line, when it cleans" do
      items = ["* Bring a pen.", "* Bring a notepad.", "* Bring water.",
               "- [ ] Read the brief.", "- [ ] Listen.", "- [ ] Write the notes up."]
      expect(described_class.clean(items.join("\n"), :md).split("\n")).to eq(items)
    end

    context "in HTML" do
      # Nokogiri is not in the bundle; the fetch code installs it through bundler/inline, so the spec does too.
      before(:all) do
        begin
          require "nokogiri"
        rescue LoadError
          ProbeCorpus.load_nokogiri
        end
      rescue StandardError, LoadError => e
        skip "Nokogiri could not be loaded (#{e.message}); html_to_blocks is not tested"
      end

      def blocks_of(html)
        blocks = []
        described_class.html_to_blocks(Nokogiri::HTML(html).at_css("body"), blocks, [])
        blocks
      end

      it "gives one block per item when the items hold only inline text" do
        html = "<ul><li>A pen.</li><li>A <b>notepad</b>.</li><li>Some <a href='#'>water</a>.</li></ul>"
        expect(blocks_of(html)).to eq(["- A pen.", "- A notepad.", "- Some water."])
      end

      it "gives a nested item its own block, never joined to its parent" do
        html = "<ul><li>Overview<ul><li>Scope</li><li>Goals<ul><li>Speed</li></ul></li></ul></li><li>Timeline</li></ul>"
        expect(blocks_of(html)).to eq(["- Overview", "- Scope", "- Goals", "- Speed", "- Timeline"])
      end
    end
  end

  describe ".last_capture" do
    it "takes the newest 200 capture dated on or before the capture cutoff" do
      cdx = "20230105000000 200\n20221231235959 200\n20221231120000 301\n20200101000000 200\n"
      expect(described_class.last_capture(cdx)).to eq("20221231235959")
    end

    it "returns nil when no capture is a 200 on or before the cutoff" do
      expect(described_class.last_capture("")).to be_nil
      expect(described_class.last_capture("20230105000000 200\n")).to be_nil
      expect(described_class.last_capture("20221231120000 301\n")).to be_nil
    end
  end

  it "freezes every incident at a capture dated on or before the capture cutoff" do
    timestamps = ProbeCorpus::INCIDENTS.map { |row| row[3] }.compact
    expect(timestamps).to all(match(/\A\d{14}\z/).and(be <= ProbeCorpus::CAPTURE_CUTOFF))
  end

  describe ".crs_version" do
    html = ->(source = nil) { [{ "format" => "PDF" }, { "format" => "HTML", "filename" => "files/x.html", "source" => source }.compact] }

    it "takes the newest version on or before the cutoff whose HTML was not made from the PDF" do
      report = { "versions" => [
        { "date" => "2023-02-01", "formats" => html.call },
        { "date" => "2022-06-01", "formats" => html.call("pymupdf") },
        { "date" => "2021-03-01", "formats" => html.call },
        { "date" => "2019-01-01", "formats" => html.call },
      ] }
      expect(described_class.crs_version(report)).to eq(["2021-03-01", "files/x.html"])
    end

    it "returns nil when every version is after the cutoff" do
      report = { "versions" => [{ "date" => "2023-01-01", "formats" => html.call }] }
      expect(described_class.crs_version(report)).to be_nil
    end
  end

  it "refuses an unknown rule id" do
    expect { described_class.probe(["no-such-rule"], corpus: @corpus) }.to raise_error(ArgumentError, /unknown rule: no-such-rule/)
  end

  it "takes the same judge sample every time, within the word budget, each text a prefix of its file" do
    stub_const("ProbeCorpus::JUDGE_SAMPLE_WORDS", 50)
    sample = described_class.judge_sample(@corpus, "design")

    expect(described_class.judge_sample(@corpus, "design")).to eq(sample)
    expect(sample.sum { |_label, text| text.split.size }).to be <= 50
    sample.each { |label, text| expect(File.read(File.join(@corpus, label))).to start_with(text) }
  end
end

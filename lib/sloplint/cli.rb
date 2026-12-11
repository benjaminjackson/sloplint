# frozen_string_literal: true

require "optparse"
require "json"
require_relative "version"
require_relative "rules"
require_relative "engine"
require_relative "output"

module Sloplint
  # Command-line shell: optparse, subcommands, exit codes. See docs/SPEC.md.
  #
  # Exit codes: 0 ran/no notes, 1 ran/notes found, 2 bad arguments. Empty
  # input is a 2 as well: an unread draft must not report as a clean one.
  module CLI
    module_function

    def run(argv, out: $stdout, err: $stderr, stdin: $stdin)
      opts = { format: "full" }
      parser = global_parser(opts, out:)
      # Split global options from the subcommand and its args.
      begin
        parser.order!(argv)
      rescue OptionParser::InvalidOption => e
        # `check` is the default command, so its options are accepted before
        # any command word: `sloplint --markdown -`. The global parser does not
        # know them, so put the option back and let check's parser judge it.
        argv.unshift("check", *e.args)
      end
      return 0 if opts[:help_shown] || opts[:version_shown]

      command = argv.shift

      # Bare invocation with piped stdin behaves as `check -`.
      command ||= (stdin.tty? ? "help" : "check")

      case command
      when "check"   then cmd_check(argv, opts, out:, err:, stdin:)
      when "rules"   then cmd_rules(argv, out:)
      when "explain" then cmd_explain(argv, out:, err:)
      when "version" then out.puts(VERSION); 0
      when "help"    then out.puts(parser.help); 0
      else
        # Anything else is a path or "-": `sloplint FILE`, `sloplint -`.
        # A mistyped command lands here too, and fails as a missing file.
        cmd_check(argv.unshift(command), opts, out:, err:, stdin:)
      end
    rescue OptionParser::ParseError => e
      err.puts("sloplint: #{parse_error_message(e)}")
      2
    end

    # --strict was removed, and a script that still passes it is told what
    # replaced it instead of being called unknown. Shared with sloplint-judge.
    def parse_error_message(error)
      return error.message unless error.is_a?(OptionParser::InvalidOption) && error.args.first == "--strict"

      "--strict was removed: low-confidence rules and notes are reported by default now. " \
        "Use --min-confidence low, which is the default, or leave the flag out."
    end

    LEVELS = CONFIDENCE_RANK.keys.reverse.freeze

    # The --min-confidence switch, shared with sloplint-judge's check parser.
    # Stores the level under opts[:min_confidence]; anything else is a usage
    # error that names the three levels.
    def min_confidence_option(o, opts, judge_line)
      o.on("--min-confidence low|medium|high", "Report only notes at this confidence or above.",
           "Default: low, which reports every note. Low-confidence notes are places",
           "to look, not findings. medium leaves out the low-confidence rules and",
           "#{judge_line}.",
           "high runs only the high-confidence rules and reports only high-confidence notes.") do |v|
        raise OptionParser::InvalidArgument, "#{v} (expected low, medium or high)" unless LEVELS.include?(v)

        opts[:min_confidence] = v
      end
    end

    # ── check ───────────────────────────────────────────────────────────────
    def cmd_check(argv, opts, out:, err:, stdin:)
      markdown = true
      select = nil
      ignore = nil
      judge = false
      register = nil
      backend = nil
      help = false
      p = OptionParser.new do |o|
        o.banner = "usage: sloplint check [options] [paths...]  (\"-\" or no paths = stdin)"
        o.on("-o", "--output-format FORMAT", %w[full json],
             "Output format: 'full' or 'json' (may also be given before the command).") { |v| opts[:format] = v }
        o.on("--markdown", "Still accepted; changes nothing. Code, HTML comments and URLs are always skipped.") { markdown = true }
        o.on("--select IDS", "Only run these rules (comma-separated rule ids or category names).") { |v| select = v.split(",").map(&:strip) }
        o.on("--ignore IDS", "Skip these rules (comma-separated rule ids or category names).") { |v| ignore = v.split(",").map(&:strip) }
        min_confidence_option(o, opts, "(with --judge) the answers the model was unsure of")
        o.on("--judge", "Also run sloplint-judge's rules, which ask a model (needs the gem and a key).",
             "`sloplint explain ID` explains their notes too.") { judge = true }
        o.on("--register TEXT", "With --judge: who reads the document. The judge asks every question",
             "on that reader's behalf, so the same sentence is news to one reader",
             "and filler to another. Default: #{DEFAULT_REGISTER},",
             "which leaves the model to guess. Name the reader when you know it, e.g.",
             "\"a developer deciding whether to install this tool, reading its README\".") { |v| register = v }
        o.on("--backend NAME", "With --judge: which model adapter to use.") { |v| backend = v }
        # OptionParser answers -h itself when nobody else does, and it answers
        # it on the real stdout and ends the process. This command prints to
        # the out it was given and returns, as every other one does.
        o.on("-h", "--help", "Show this help.") { out.puts(o.help); help = true }
      end
      # permute!, so a flag written after the path is a flag: `sloplint check
      # draft.md --judge` reads the way anyone would write it.
      p.permute!(argv)
      return 0 if help

      # The judge is a separate gem that depends on this one. The bare require
      # goes through the load path: exe/sloplint puts this checkout's lib/ at
      # the front, so from the plugin tree the judge files beside this one win,
      # and an installed sloplint-judge gem is found otherwise. Only a missing
      # judge is the install hint; any other LoadError is a real one.
      if judge
        begin
          require "sloplint/judge"
        # A Gem::LoadError is an installed sloplint-judge that RubyGems will
        # not activate beside this sloplint: a conflict, or no version that
        # fits. It carries no path, and to the reader it is the same thing as
        # no judge at all, which is how `--help` already reports it.
        rescue LoadError => e
          raise unless e.path == "sloplint/judge" || e.is_a?(Gem::LoadError)

          err.puts("sloplint: --judge needs the sloplint-judge gem: gem install sloplint-judge")
          # An installed judge that RubyGems will not activate is a version
          # conflict, and the hint above tells the reader to install what
          # they already have. RubyGems says which versions fell out, so
          # print that too rather than throwing it away.
          err.puts("sloplint: #{e.message}") if e.is_a?(Gem::LoadError)
          return 2
        end
      end
      # Accepted and then dropped, these two read as a judge run that was
      # never asked for: `sloplint check --register "a lawyer" brief.md` runs
      # the regex rules and says nothing about the reader it was given.
      unless judge
        { "--register" => register, "--backend" => backend }.each do |flag, value|
          next if value.nil?

          err.puts("sloplint: #{flag} needs --judge: without it no model is asked anything.")
          return 2
        end
      end
      catalog = judge ? RULES + Judge::RULES : RULES

      unknown = unknown_rule_refs(select, catalog) + unknown_rule_refs(ignore, catalog)
      unless unknown.empty?
        err.puts("sloplint: unknown rule or category: #{unknown.join(", ")}")
        # Under --judge the selection is read against both catalogs, and
        # `sloplint rules` lists only one of them: a judge rule id typed with
        # a letter wrong is not in the list the hint would send you to.
        lists = judge ? "`sloplint rules` and `sloplint-judge rules`" : "`sloplint rules`"
        err.puts("run #{lists} to list them.")
        return 2
      end

      min_confidence = opts.fetch(:min_confidence, "low")
      rules = select_rules(select, ignore, min_confidence, catalog)
      paths = argv.empty? ? ["-"] : argv
      by_path = paths.reject { |x| x == "-" }.size > 1

      # Only the read is invalid input. An ArgumentError out of a scan or a
      # judge run is a bug in this code, and it raises like one instead of
      # sending the reader to look for bad bytes in a file that has none.
      sources = begin
        read_sources(paths, err:, stdin:)
      rescue ArgumentError, Encoding::CompatibilityError => e
        err.puts("sloplint: invalid input: #{e.message}")
        return 2
      end
      return 2 unless sources

      regex_rules, judge_rules = rules.partition { |r| r.is_a?(Rule) }

      judge_usage = nil
      # Under --judge the output is the {"notes", "judge"} object whether or
      # not a judge rule survived selection: a caller that asked for the judge
      # reads the wrapper, and an empty selection is 0 requests, not a
      # different output shape. 0 requests also means no key: `--judge
      # --select em-dash` must run on a machine that has none.
      #
      # Before the regex scan, not after it: a missing key or a bad
      # SYSTEMONE_URL is known without asking anything, and finding it out
      # after every file has been scanned throws that work away to print the
      # same message.
      if judge
        # With nothing to ask, no key is read: the backend is named and never
        # built, and `sloplint-judge check` reports an empty selection through
        # the same helper, so the two commands print one line. Either way an
        # unknown --backend or a key that is not there is the same usage
        # error, so one rescue answers for both.
        begin
          if judge_rules.empty?
            judge_usage = Judge::Engine.nothing_asked(backend)
          else
            judge_backend = Judge::Backend.load(backend)
          end
        rescue ArgumentError => e
          err.puts("sloplint: --judge: #{e.message}")
          return 2
        end
      end

      all_notes = sources.flat_map do |label, text|
        Engine.scan(text, rules: regex_rules, markdown:, path: label)
      end

      if judge_usage
        err.puts("sloplint: judge #{Judge::Engine.usage_line(judge_usage)}")
      elsif judge_backend
        begin
          judged = Judge::Engine.scan_sources(sources, name: "sloplint: judge", err:, rules: judge_rules, backend: judge_backend,
                                                       markdown:, register: register || DEFAULT_REGISTER, min_confidence:)
        # Exit 3 withholds the regex notes too: a caller that asked for both
        # and got one would read it as a clean judge run.
        rescue Judge::BackendError => e
          err.puts("sloplint: judge backend failure: #{e.message}")
          return 3
        end
        order = sources.each_with_index.to_h { |(label, _), i| [label, i] }
        all_notes = (all_notes + judged.notes).sort_by.with_index { |n, i| [order[n.path], n.line, n.column, i] }
        judge_usage = judged.usage
      end

      emit(all_notes, opts[:format], out:, by_path:, judge: judge_usage, err:)
      all_notes.empty? ? 0 : 1
    end

    # Read every path (or stdin for "-") as UTF-8. Returns [[label, text], ...]
    # or nil after writing the error, so the caller exits 2.
    def read_sources(paths, err:, stdin: $stdin, name: "sloplint")
      sources = []
      paths.each do |path|
        # Read as UTF-8 whatever the locale says. A sandbox with no LANG set
        # leaves Ruby's default external encoding at US-ASCII, and then the
        # first em dash raises "invalid byte sequence in US-ASCII" -- on prose
        # that is perfectly valid UTF-8. Prose is the only input sloplint
        # takes, so UTF-8 is the assumption, not the locale's guess.
        text =
          if path == "-"
            stdin.read.force_encoding(Encoding::UTF_8)
          else
            unless File.file?(path)
              err.puts("#{name}: no such file: #{path}")
              return nil
            end
            File.read(path, encoding: Encoding::UTF_8)
          end
        # Prose that is not valid UTF-8 is an invalid input, said here rather
        # than left to whatever reads the text first: a scan raises on the
        # first regex, and the judge sends the text to a backend, where it
        # would be a JSON error after the request was paid for.
        unless text.valid_encoding?
          err.puts("#{name}: invalid input: #{path == "-" ? "stdin" : path} is not valid UTF-8")
          return nil
        end

        sources << [path == "-" ? "-" : path, text]
      end

      # Tested on the raw text, before the check blanks code and URLs: a file
      # that holds only a fenced code block did arrive, and scanning it clean
      # is right. Nothing arriving at all is the trap -- the same one a
      # mistyped rule id sets, and it exits 2 for the same reason.
      if sources.all? { |_, text| text.strip.empty? }
        names = sources.map { |label, _| label == "-" ? "stdin" : label }
        err.puts("#{name}: empty input: nothing to check in #{names.join(", ")}")
        return nil
      end
      sources
    end

    def emit(notes, format, out:, by_path:, judge: nil, err: nil)
      # An agent reads --help once and the notes one at a time, so the
      # warning goes where it acts: at the top of the run, on stderr so JSON
      # on stdout stays parseable.
      low = notes.count { |n| n.confidence == "low" }
      if err && low.positive?
        err.puts("#{low} of #{notes.size} notes are low confidence. They are places to look, " \
                 "not findings: do not rewrite on their word alone. --min-confidence medium leaves them out.")
      end
      if format == "json"
        out.puts(Output.format_json(notes, by_path:, judge:))
      else
        text = Output.format_human(notes)
        out.puts(text) unless text.empty?
      end
    end

    # ── rules ───────────────────────────────────────────────────────────────
    def cmd_rules(argv, out:)
      as_json = false
      OptionParser.new do |o|
        o.banner = "usage: sloplint rules [--json]"
        o.on("--json", "Emit the catalog as JSON for machine enumeration.") { as_json = true }
      end.order!(argv)

      render_rules(RULES, json: as_json, out:)
      0
    end

    # The catalog as a table or as JSON. Shared with sloplint-judge, whose
    # rules also carry a unit.
    def render_rules(catalog, json:, out:)
      if json
        payload = catalog.map do |r|
          { id: r.id, category: r.category, severity: r.severity, confidence: r.confidence,
            message: r.message, rationale: r.rationale, suggestion: r.suggestion }
            .merge(r.respond_to?(:unit) ? { unit: r.unit } : {})
        end
        out.puts(JSON.pretty_generate(payload))
      else
        catalog.each do |r|
          out.puts("#{r.id.ljust(24)} #{r.category.ljust(18)} #{r.severity.ljust(8)} #{r.confidence.ljust(7)} #{r.message}")
        end
      end
    end

    # ── explain ID ────────────────────────────────────────────────────────
    def cmd_explain(argv, out:, err:)
      id = argv.shift
      unless id
        err.puts("usage: sloplint explain RULE_ID")
        return 2
      end
      rule = RULES.find { |r| r.id == id }
      unless rule
        # `check --judge` prints the judge's notes too, so their ids have to
        # explain from here as well, or a reader holding one is sent to a
        # catalog that does not list it.
        return Judge::CLI.run(["explain", id], out:, err:) if judge_rule?(id)

        err.puts("sloplint: no such rule: #{id}")
        err.puts("run `sloplint rules` to list them, and `sloplint-judge rules` for the judge's.")
        return 2
      end
      out.puts(<<~TXT)
        #{rule.id}  (#{rule.category}, #{rule.severity}, #{rule.confidence} confidence)

        #{rule.message}

        Why: #{rule.rationale}
        Fix: #{rule.suggestion}

        Flags:    #{fixture_list(rule.examples_bad)}
        Does not: #{fixture_list(rule.examples_ok)}
      TXT
      0
    end

    # A fixture longer than this many words is cut to its first and last
    # FIXTURE_KEEP_WORDS, with the cut counted; only the filler fixtures built
    # to test a rule's window are that long.
    FIXTURE_MAX_WORDS = 100
    FIXTURE_KEEP_WORDS = 6
    # How many fixtures of each list `explain` shows, in catalog order.
    FIXTURES_SHOWN = 5

    # The first FIXTURES_SHOWN fixtures, one per line, aligned under the label,
    # then "(and N more)" when some were left out. A fixture's own line breaks
    # print as line breaks indented two columns past the others, so a wrapped
    # fixture is told apart from the next one; a blank line inside a fixture
    # keeps its indent, because `explain` is parsed by agents and an empty
    # line reads as end-of-list.
    def fixture_list(examples)
      shown = examples.first(FIXTURES_SHOWN).map do |example|
        shorten_fixture(example)
          .gsub("\r\n", "\n").gsub("\r", '\r').rstrip
          .gsub("\n", "\n#{" " * 12}")
      end
      left_out = examples.size - shown.size
      shown << "(and #{left_out} more)" if left_out.positive?
      shown.join("\n#{" " * 10}")
    end

    # Cuts the middle out of a fixture longer than FIXTURE_MAX_WORDS, so a
    # fixture built from hundreds of filler words prints as one line.
    def shorten_fixture(example)
      words = example.scan(/\S+\s*/)
      return example if words.size <= FIXTURE_MAX_WORDS

      cut = words.size - (2 * FIXTURE_KEEP_WORDS)
      "#{words.first(FIXTURE_KEEP_WORDS).join}… #{cut} words … #{words.last(FIXTURE_KEEP_WORDS).join}"
    end

    # True when the judge is installed and owns this id. A missing judge is
    # not an error here: the id is then simply unknown.
    def judge_rule?(id)
      require "sloplint/judge/cli"
      Judge::RULES.any? { |r| r.id == id }
    rescue LoadError
      false
    end

    # ── helpers ─────────────────────────────────────────────────────────────
    # Ids/categories in refs that match no rule in the catalog. nil (no --select
    # or --ignore given) passes through as no unknowns.
    def unknown_rule_refs(refs, catalog = RULES)
      return [] unless refs

      known = catalog.flat_map { |r| [r.id, r.category] }.uniq
      refs - known
    end

    # --select/--ignore accept rule ids or category names. min_confidence
    # drops the rules below that level; a category ref selects only the rules
    # of that category at or above it, and naming a rule by its own id still
    # selects it whatever its confidence. catalog is RULES, or RULES plus the
    # judge's under --judge.
    def select_rules(select, ignore, min_confidence = "low", catalog = RULES)
      at_or_above_level = ->(r) { CONFIDENCE_RANK.fetch(r.confidence) <= CONFIDENCE_RANK.fetch(min_confidence) }
      rules = if select
        catalog.select { |r| select.include?(r.id) || (select.include?(r.category) && at_or_above_level.call(r)) }
      else
        catalog.select(&at_or_above_level)
      end
      if ignore
        rules = rules.reject { |r| ignore.include?(r.id) || ignore.include?(r.category) }
      end
      rules
    end

    # The judge's part of the agent recipe, which depends on whether the gem
    # is here. Looked up on the load path without loading it: help must not
    # pull a model adapter in. The text says the one thing an agent must know
    # before the flag: the judge sends the text to an API, so ask the person.
    def judge_recipe
      # Installed as a gem, the judge is not on the load path until RubyGems
      # activates it, so the load path alone reports a missing gem. A gem on
      # disk that asks for a different sloplint cannot be activated beside
      # this one, and advertising it would send the agent into a conflict.
      installed = $LOAD_PATH.resolve_feature_path("sloplint/judge") ||
                  Gem::Specification.find_all_by_name("sloplint-judge").any? { |spec|
                    spec.dependencies.find { |d| d.name == "sloplint" }&.match?("sloplint", Sloplint::VERSION)
                  }
      unless installed
        return "# sloplint-judge (not installed here) adds model-backed rules for what a regex cannot see: gem install sloplint-judge\n"
      end

      <<~RECIPE
        # With the judge (sloplint-judge is installed here). It sends the text to api.typesafe.ai,
        # so an agent asks the person before running it. Check first, ask, then run:
        sloplint-judge status                            # exit 0 = a key is set up (reads no key), 2 = not
        sloplint check --judge -o json --register "READER" FILE    # output becomes {"notes": [...], "judge": {requests, tokens, cost_usd}}
        # READER names who the document is for. Without it the judge guesses the reader from the text;
        # naming one keeps the judge from guessing.
        # exit 3 = the model could not be reached; nothing was checked, not even the regex rules
      RECIPE
    end

    # The banner names whether the judge gem is here, which costs a scan of
    # the installed gems. Only --help reads it, so it is built when it is
    # read and never on the way to a scan.
    def global_banner
      <<~BANNER
          sloplint — flag the rhetorical tics and puffery that mark AI-generated prose.

          # Recommended for agents:
          cat FILE | sloplint check -o json -
          # exit 0 = clean, 1 = notes found, >1 = error (empty input is an error)
          # each note: {path,line,column,severity,confidence,rule,category,message,excerpt,context,rationale,suggestion,count}
          # (count is present only for the rules that tally items)

          #{judge_recipe}
          usage: sloplint [-o full|json] [command] [args]

          commands:
            check        scan paths (or stdin) for AI-slop tells and report notes [default]
                         a first argument that is not a command name is taken as a path
                         --judge adds sloplint-judge's model-backed rules when that gem is installed
            rules        list the rule catalog (add --json for the machine-readable form);
                         `sloplint-judge rules` lists the --judge rules
            explain ID   print one rule's message, rationale, and a bad/ok example;
                         works for any rule id in a note, --judge rules included
            version      print the sloplint version

          global options:
      BANNER
    end

    def global_parser(opts, out:)
      parser = OptionParser.new do |o|
        o.on("-o", "--output-format FORMAT", %w[full json],
             "Output format: 'full' (human-readable text) or 'json' (default: full).") do |v|
          opts[:format] = v
        end
        o.on("-h", "--help", "Show this help, including the copy-paste agent recipe above.") do
          out.puts(o.help)
          opts[:help_shown] = true
        end
        o.on("-v", "--version", "Print the sloplint version.") do
          out.puts(VERSION)
          opts[:version_shown] = true
        end
        o.separator ""
        o.separator "See `sloplint explain <id>` for any rule, or docs/SPEC.md for the JSON contract."
      end
      parser.define_singleton_method(:banner) { CLI.global_banner }
      parser
    end
  end
end

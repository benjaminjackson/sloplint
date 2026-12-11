# frozen_string_literal: true

module Sloplint
  # A rule is data, not code. See docs/SPEC.md "Rule model".
  #
  # count_group: a Regexp scanned over the matched text to tally items; when set,
  #   the Note carries `count` and the message may interpolate %{count}.
  # skip: Regexps that, if they match the matched text, drop the note (exclusions).
  # severity: what the construct costs the prose -- "error", "warning", "info".
  # confidence: how likely a match is a false positive -- "high", "medium", "low".
  #   --min-confidence medium or high leaves a "low" rule out unless its own id is selected.
  Rule = Data.define(
    :id, :category, :severity, :confidence, :pattern, :message, :suggestion,
    :examples_bad, :examples_ok, :count_group, :skip, :rationale
  ) do
    def initialize(count_group: nil, skip: [], rationale: nil, **rest)
      super
    end
  end

  # A paragraph break: a newline, a line holding nothing but spaces (a
  # non-breaking space among them, since the editors that emit curly
  # apostrophes emit those), and another newline.
  PARA_BREAK = /\r?\n[ \t\u00A0]*\r?\n/

  # A gap that may hard-wrap but never crosses a paragraph break. A
  # non-breaking space is a gap too. thats-the-whole, is-the-whole-x and
  # WHOLE_CLOSERS share it.
  WRAP_GAP = /(?:[ \t\u00A0]|(?!#{PARA_BREAK})\r?\n)/

  # The nouns "that's the whole N" closes on. thats-the-whole owns the
  # demonstrative form and is-the-whole-x yields it, so both patterns
  # interpolate this one fragment and the lists cannot drift. "value" and
  # "fix" must end the sentence or the paragraph, or run into one of the
  # words a closer trails off on (a preposition, a pronoun, a determiner,
  # "right", "though", "now"), because "value chain", "value-add" and
  # "fix list" name things. The older nouns compound too ("game plan") and
  # ship as
  # they always have; only the two new ones were probed for it. The list
  # of tails is an allowlist and stays one: a blocklist of compound heads
  # would widen every time a new compound turned up. A hyphen or an
  # apostrophe ends the closer only after a gap, since with no gap it is
  # part of the compound; an opening delimiter after a gap (an emphasis
  # marker, a backtick, a quote, a bracket) is not an end either, since it
  # opens the next word ("value *chain*", "fix `list`"). Every check
  # blanks a code span to spaces, so a run of two or more spaces after
  # "value" or "fix" is a blanked span, not a gap, and ends nothing: the
  # tail after it is not read as the closer's. A numbered list
  # item on the next line ends the closer like a bullet does. Prepositions
  # stay tails although "value at risk" and "value for money" name things;
  # a tail list is not the place to enumerate compounds. The
  # gap may hard-wrap but never crosses a paragraph break, so
  # "value\nchain" is still the compound, and a heading, which ends at a
  # blank line, still ends on the noun. The character classes are
  # Unicode-aware, so a non-breaking space is a space and an accented
  # letter is a letter.
  WHOLE_CLOSERS = /point|game|thing|deal|story|ballgame|ball#{WRAP_GAP}+game|(?:value|fix)(?![ \t\u00A0]{2})(?=[^[:word:][:space:]'’-]|#{WRAP_GAP}+(?:[^[:word:][:space:]*_`"'‘“(\[{~]|\d+[.)][ \t])|#{WRAP_GAP}*(?:\z|#{PARA_BREAK}|(?:of|to|for|in|on|at|with|here|there|behind|right|though|now|anyway|really|from|over|after|and|but|so|as|that|which|if|when|because|since|unless|until|once|while|where|i|we|you|he|she|it|they|the|a|an|this|these|those|every|any|my|our|your|his|her|their|its)\b))/i

  # Nouns that only ever name the writer's own construction -- never a
  # concrete object, a person, or an idiom -- and that all four of
  # clean-x, cleanest-x, honest-x and most-honest-x already matched before
  # this constant existed. "comparison" and "through-line" read the same way
  # but are each missing from one rule's original list (clean-x never had
  # "comparison", cleanest-x never had "through-line"), so both stay out of
  # this constant and inline in the three rules that carry them -- putting
  # either one here would add a match the fourth rule never had.
  WRITERS_OWN_CONSTRUCTION_NOUNS = "framing|formulation|mapping|abstraction"

  # A sentence of at least sixty characters, ending in sentence-ending
  # punctuation followed by one or two spaces -- the setup mic-drop-closer's
  # kicker needs before it looks for the closer. The atomic group (?>...) is
  # load-bearing against catastrophic backtracking; see the comment on
  # mic-drop-closer's pattern for the incident that made it necessary.
  SENTENCE_OF_SIXTY_CHARACTERS_ENDING_IN_PUNCTUATION_AND_SPACE =
    /(?:^|(?<=[.!?])[ \t]{1,2})(?>(?:[^.!?\n\s]|(?<![ \t])[ \t]{1,2}(?![ \t])|\r?\n(?!\s*\n)[ \t]*){60,})[.!?][ \t]{1,2}/

  # real-x-real-y interpolates this fragment after each of its two "real"s, so
  # a later narrowing can only ever apply to both at once -- two copies typed
  # out separately could drift, one gaining an exception the other never
  # sees. Function words that only ever continue a predicative "is real",
  # then the fixed senses common in this register that are never the
  # doubled-intensifier tell: real time, real-world, the math sense (real
  # numbers/roots), real user (monitoring), real estate, real money.
  REAL_X_REAL_Y_EXCLUDED_NEXT_WORD =
    "and|but|or|nor|yet|too|enough|itself|indeed|which|that|here|there|so" \
    "|time|world|numbers?|roots?|money|estate|user"

  # The abstract heads the-x-is-the-x repeats across the copula: nouns that
  # cannot name a specific object. the-x-is-not-the-x skips them, so the
  # negated form of these heads is reported once, by the-x-is-the-x.
  THE_X_HEADS = "reason|problem|question|lesson|difference|trick|move|goal|tell|pattern|insight|takeaway|shift|bet|catch|bottleneck|issue|game|cause|failure|magic|challenge|tension|irony|paradox|trap"

  RULES = [
    Rule.new(
      id: "no-x-no-y",
      category: "cadence",
      severity: "warning",
      confidence: "high",
      # Comma chains only: "no fluff, no filler, no jargon". The comma is the
      # evidence -- it makes the parallelism deliberate. Fragment chains split
      # by sentence punctuation are a separate, quieter rule (no-x-no-y-frag),
      # because periods are not an authorial choice the way commas are.
      pattern: /\bno\s+[\w'-]+,\s+no\s+[\w'-]+(?:,?\s+(?:and\s+)?no\s+[\w'-]+)*/i,
      message: '"No X, no Y" chain (%{count} items) reads as AI cadence.',
      suggestion: "Cut the chain or make it one plain sentence.",
      count_group: /\bno\b/i,
      examples_bad: ["No fluff, no filler, no jargon."],
      examples_ok: ["No parking on Sundays."],
      rationale: "Asyndetic negation chains are a signature model cadence, near-absent from " \
                 "human prose at any length. A careful writer occasionally stacks two (and, " \
                 "rarely, more), but a model reaches for the pattern constantly."
    ),
    Rule.new(
      id: "no-x-no-y-frag",
      category: "cadence",
      severity: "warning",
      confidence: "medium",
      # The same cadence built from sentence fragments: "No fluff. No filler."
      # Medium confidence, because the shape is genuinely ambiguous --
      # two short "no" sentences in a row is also just writing ("No one moved.
      # No one spoke."). The agent reading the flag decides; see rationale.
      #
      # Two structural guards keep it from reporting chains that are not in the
      # text at all. A link must START a sentence, so an ordinary sentence
      # cannot donate its tail ("There was no bread." + "No milk either." is
      # one sentence and one fragment, not a chain). And the separator is at
      # most two spaces, so a blanked-out code span or URL
      # cannot silently weld two distant fragments together. Links may cross a
      # hard-wrapped newline (\r\n included) but never a paragraph break.
      pattern: /(?:^|(?<=[.;!?])[ \t]{1,2})\K
                no[ \t]+[\w'-]+(?:[ \t]+[\w'-]+)?[ \t]*[.;!]
                (?:(?:[ \t]{1,2}|\r?\n(?!\s*\n)[ \t]*)
                   (?:and[ \t]+)?no[ \t]+[\w'-]+(?:[ \t]+[\w'-]+)?[ \t]*[.;!])+/ix,
      message: '"No X. No Y." fragment chain (%{count} items) reads as AI cadence.',
      suggestion: "Cut the chain or make it one plain sentence.",
      count_group: /\bno\b/i,
      examples_bad: [
        "No fluff. No filler. No jargon.",
        "No fees; no contracts; no hidden charges.",
        # Hard-wrapped Markdown: the chain survives one newline.
        "No fluff.\nNo filler."
      ],
      examples_ok: [
        "No parking on Sundays.",
        # A link must start a sentence, so this donates no tail.
        "There was no bread. No milk either.",
        "Say no more. No worries.",
        # Two fragments split by a paragraph break never chain.
        "No answer.\n\nNo one was home when we finally arrived."
      ],
      rationale: "The fragment form of the same cadence, and the weaker signal of the two: the " \
                 "comma chain is one authored sentence, while this is just short sentences in " \
                 "sequence, which human prose also does. It's rare in careful writing, but a " \
                 "deliberate staccato run ('No one moved. No one spoke.') has the identical " \
                 "shape and is not a tell. Treat a flag here as a question, not a verdict."
    ),
    Rule.new(
      id: "thats-the-whole",
      category: "closer",
      severity: "warning",
      confidence: "high",
      # The nouns are WHOLE_CLOSERS. "value" and "fix" are the closers agents
      # write in technical prose ("That's the whole fix"), where the
      # contraction keeps them out of is-the-whole-x, which sees only "is".
      # Either apostrophe counts; editors emit the curly one.
      pattern: /\b(?:that|this)(?:['’]s|#{WRAP_GAP}+is)#{WRAP_GAP}+the#{WRAP_GAP}+whole#{WRAP_GAP}+(?:#{WHOLE_CLOSERS})\b/i,
      message: '"That\'s the whole point/game/…" is a stock LLM closer.',
      suggestion: "Say the point directly instead of announcing it.",
      examples_bad: [
        "That's the whole point.",
        "That's the whole value of a typed error.",
        "That's the whole fix; the cache was already right.",
        "That’s the whole value here.",
        "That's the whole fix right there.",
        "That's the whole fix that was needed.",
        "That's the whole fix the reviewer asked for.",
        # A blank line holding only a non-breaking space is still blank.
        "## That's the whole fix\n\u00A0\nApply it.",
        # A dash or a bullet after a gap ends the closer; only a glued
        # hyphen joins a compound.
        "That's the whole fix -- the cache was already right.",
        "- Cache key was stale.\n- That's the whole fix\n- Tests pass.",
        "2. That's the whole fix\n3. Tests pass.",
        # A heading ends on the noun with no full stop.
        "## That's the whole fix\n\nApply it and rerun the suite."
      ],
      examples_ok: [
        "This is the whole cake.",
        # An unlisted noun stays clean, however closer-shaped the sentence.
        "That's the whole history of the case.",
        # "value" and "fix" running on into a compound name a thing.
        "That's the whole value chain, end to end.",
        "That's the whole value\nchain, end to end.",
        # The gap is a non-breaking space.
        "That's the whole value\u00A0chain, end to end.",
        "That's the whole value *chain*, end to end.",
        "That's the whole fix `list` for the release.",
        "That's the whole fix (list) for the release.",
        "That's the whole value-add of the consultant.",
        "That's the whole value's worth.",
        "That's the whole fix list for the release.",
        # A paragraph break is not a gap, inside the two-word noun or
        # before any noun.
        "That's the whole ball\n\ngame.",
        "That's the whole\n\npoint."
      ],
      rationale: "The 'that's the whole X' flourish is a model tic for landing a paragraph."
    ),
    Rule.new(
      id: "is-the-whole-x",
      category: "closer",
      severity: "warning",
      confidence: "medium",
      # The generic form of thats-the-whole: a subject, then "is the whole /
      # real / actual / entire N" with N from a closed abstract list. "That
      # periodicity is the whole tell.", "Consistency is the real test." The
      # match opens on the subject's last word, so the note points at the
      # sentence and not at a space. Two older rules own two exact shapes,
      # and those are yielded so nothing is reported twice: "that/this is
      # the whole N" for every N in WHOLE_CLOSERS to thats-the-whole (the
      # lookahead interpolates the same fragment), and "is the entire
      # point/game/thing/deal/story" to is-the-entire; every
      # other subject and noun flags here, so "This is the real test." is
      # not lost. A question is not a closer, so an interrogative subject
      # (what, which, who, where, when, how) is out. "only" is left out
      # because "is the only thing" is ordinary speech; "deal", "thing" and
      # "cost" because "the real deal", "the real thing" and "the whole cost"
      # are idioms or quantities. The noun may not run on into a compound
      # ("problem-solver"). Gaps may cross a hard-wrapped newline but never
      # a paragraph break. Medium confidence: "the real question" and
      # "the whole point" are also how people talk.
      pattern: /(?<![\w'’-])
                (?!(?:that|this)#{WRAP_GAP}+(?:is)#{WRAP_GAP}+(?:the)#{WRAP_GAP}+(?:whole)#{WRAP_GAP}+(?:#{WHOLE_CLOSERS})(?![\w'’-]))
                (?!(?:what|which|who|where|when|how)(?![\w'’-]))
                [\w'’-]+#{WRAP_GAP}+(?:is)#{WRAP_GAP}+(?:the)#{WRAP_GAP}+
                (?:(?:whole|real|actual)#{WRAP_GAP}+(?:tell|point|game|story|trick|question|problem|issue|lesson|job|work|move|test|signal|difference|answer|risk|goal|reason|pattern|insight|takeaway|shift|bet|win|catch|gap|bottleneck|value|skill|challenge|fix)
                  |entire #{WRAP_GAP}+(?!(?:point|game|thing|deal|story)(?![\w'’-]))(?:tell|point|game|story|trick|question|problem|issue|lesson|job|work|move|test|signal|difference|answer|risk|goal|reason|pattern|insight|takeaway|shift|bet|win|catch|gap|bottleneck|value|skill|challenge|fix))(?![\w'’-])/ix,
      message: '"… is the whole/real N" is a stock LLM closer.',
      suggestion: "Say the point directly instead of ranking it.",
      examples_bad: [
        "That periodicity is the whole tell.",
        "Consistency is the real test.",
        "Getting the handoff right is the actual work.",
        # Not thats-the-whole's nouns, so not yielded.
        "This is the real test.",
        "That is the actual problem.",
        # "entire" with a noun is-the-entire does not own.
        "Timing is the entire tell.",
        # A hard-wrapped closer survives one newline.
        "Consistency\nis the real test."
      ],
      examples_ok: [
        # Left to thats-the-whole, an old noun and a widened one.
        "That is the whole point.",
        "That is the whole fix.",
        # Left to is-the-entire.
        "Timing is the entire game.",
        # "only" is ordinary speech.
        "Sleep is the only thing that helps.",
        "The real question was never asked.",
        # Idioms and quantities.
        "Clojure is the real deal, and so is the REPL.",
        "The 1962 recording is the real thing.",
        "The remaining balance is the whole cost of the repair.",
        # A compound with a listed noun.
        "She is the real problem-solver on the team.",
        # A question is not a closer.
        "What is the real difference between the two plans?",
        "Nobody knows what is the actual cost of storage.",
        # A paragraph break is not a gap.
        "Consistency\n\nis the real test."
      ],
      rationale: "Ranking a claim as 'the whole point' or 'the real test' is how a model " \
                 "lands a paragraph without adding to it. People say it too, so one is a " \
                 "question; several in a draft should be read as a warning."
    ),
    Rule.new(
      id: "bare-equative",
      category: "closer",
      severity: "warning",
      confidence: "medium",
      # A sentence that opens on an abstract head noun and equates it with
      # something: "The tell here is the periodicity.", "The problem is not
      # the tool.", "The lesson is the handoff." The head noun list is closed
      # and holds only nouns that cannot name an object, the same list
      # the-x-is-the-x uses: "the key is the brass thing on the hook" and
      # "the cost is the price of the ticket" are definitions that tell the
      # reader something. The sentence must start on "The", at a sentence
      # start or after a list marker, and the copula ("is", "is not",
      # "isn't") must be followed by "the" and a lowercase word, so a
      # predicate adjective ("The problem is real"), an indefinite ("The
      # answer is a mess"), a pointing complement ("the same", "the one",
      # "the first"), and a proper noun ("the Slack thread") are all out.
      # Gaps may cross a hard-wrapped newline but never a paragraph break.
      # Medium confidence: "The problem is the cost" is how people write too,
      # at about four per million words on Hacker News; it is the density that
      # tells.
      pattern: /(?:^|(?<=[.!?])[ \t]{1,2})(?:[-*+•][ \t]+|\d+[.)][ \t]+)?\KThe(?:[ \t]|\r?\n(?!\s*\n))+
                (?:tell|point|question|problem|issue|lesson|difference|trick|move|risk|goal|reason|pattern|insight|takeaway|shift|bet|catch|gap|bottleneck|failure|mistake|secret|magic|challenge|tension|trap)(?:[ \t]|\r?\n(?!\s*\n))+
                (?:here(?:[ \t]|\r?\n(?!\s*\n))+)?is(?:n['’]t|(?:[ \t]|\r?\n(?!\s*\n))+not)?(?:[ \t]|\r?\n(?!\s*\n))+ the(?:[ \t]|\r?\n(?!\s*\n))+(?!(?:one|same|only|first|last|best|worst|next|other|latter|former)\b)(?-i:(?=[a-z]))/x,
      message: '"The X is the Y." is the AI definitional equative.',
      suggestion: "Say what the thing does or why it matters, instead of what it equals.",
      examples_bad: [
        "The tell here is the periodicity.",
        "The lesson is the handoff, not the tool.",
        "The problem is not the tool. It is the habit.",
        "The problem isn't the handoff.",
        # The pair's usual habitat.
        "- The point is the cadence.",
        # A hard-wrapped equative survives one newline.
        "The problem is the\ncost."
      ],
      examples_ok: [
        "The problem is real.",
        "The answer is a mess of caveats.",
        # Not at a sentence start.
        "We think the problem is the handoff.",
        # Concrete heads are definitions.
        "The key is the brass thing on the hook.",
        "The cost is the price of the ticket plus tax.",
        # Pointing complements.
        "The story is the one she told last week.",
        "The reason is the same: space.",
        "The point is the first item on the list.",
        # A proper noun.
        "The tell is the Slack thread.",
        # A paragraph break is not a gap.
        "The problem is the\n\ncost."
      ],
      rationale: "Opening on an abstract noun and equating it with a second noun phrase " \
                 "states a diagnosis as a definition, which sounds settled and explains " \
                 "nothing. People write the shape too, so one is a question; several in " \
                 "a draft should be read as a warning."
    ),
    Rule.new(
      id: "epistrophe",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # Two clauses that end on the same two-word phrase, the second closing
      # the sentence: "built for one desk, and almost no job is done at one
      # desk." Two backreferences catch the repeat, one per word, so the
      # phrase may be hard-wrapped at either occurrence. The phrase may not
      # open on an article, since "in the report, and … in the report" is
      # ordinary; its second word must be four letters or more; and the
      # second clause is five to sixty characters with no internal
      # punctuation, opening on a word, with whitespace runs capped at two
      # spaces (or a hard wrap with a small indent), so a code span or URL
      # blanked before the scan cannot weld a false repeat. On by default:
      # read in the engineering register, just over half of its hits were
      # ones a reader would rewrite. It is a named figure writers also use
      # on purpose, and some hits are plain phrase reuse, so it sits at
      # medium confidence and info.
      pattern: /\b((?!the\b|a\b|an\b)[\w'’-]+)(?:[ \t]|\r?\n(?!\s*\n)[ \t]{0,4})+([\w'’-]{4,}),(?:[ \t]{1,2}|\r?\n(?!\s*\n)[ \t]{0,4})(?:(?:and|but)(?:[ \t]|\r?\n(?!\s*\n)[ \t]{0,4})+)?
                (?=\w)(?:[^.,;:!?\n\s]|(?<![ \t])[ \t]{1,2}(?![ \t])|\r?\n(?!\s*\n)[ \t]{0,4}){5,60}?\b\1(?:[ \t]|\r?\n(?!\s*\n)[ \t]{0,4})+\2[.!?]/ix,
      message: "Two clauses ending on the same phrase (epistrophe) read as AI cadence.",
      suggestion: "Vary the second ending, or cut the repeat.",
      examples_bad: [
        "The tool was built for one desk, and almost no job is done at one desk.",
        "They wanted a shared file, but nobody would maintain a shared file.",
        # A hard-wrapped repeat survives one newline, in either clause.
        "The tool was built for one desk, and almost no job\nis done at one desk.",
        "The tool was built for one\ndesk, and almost no job is done at one desk."
      ],
      examples_ok: [
        "The tool was built for one desk, and almost no job is done alone.",
        # A repeat across a sentence boundary is two sentences.
        "They wanted a shared file. Nobody would maintain a shared file.",
        # An article-led phrase is ordinary repetition.
        "It was in the report, and the numbers were in the report.",
        # The second word must be four letters or more.
        "I like the blue one, and she likes the blue one.",
        # The second clause is at most sixty characters.
        "The tool was built for one desk, and almost no job anywhere in the whole company across all of its many offices is done at one desk.",
        # No internal punctuation in the second clause.
        "The tool was built for one desk, and, as it happens, no job is done at one desk.",
        # Blanked text cannot make the second clause.
        "It was tuned for one desk, and                                   on one desk."
      ],
      rationale: "Ending consecutive clauses on the same phrase is a figure of emphasis, " \
                 "and a model reaches for it whenever it wants a sentence to land. Some of " \
                 "what the pattern catches is plain phrase reuse, so read the sentence " \
                 "before rewriting it; several in a draft should be read as a warning."
    ),
    Rule.new(
      id: "phrase-echo",
      category: "cadence",
      severity: "info",
      confidence: "low",
      # The same three words again a few paragraphs on. Three consecutive
      # words, each four characters or more and lowercase-led, one of them
      # six letters with nothing but letters, and the same three again
      # within about 400 words. That is the whole defence, and it is
      # structural: length drops the function-word runs, the all-letters
      # word drops the contractions and hyphenated compounds that would
      # otherwise pass on characters alone, case drops the names and
      # headings. The gaps inside the phrase are capped at two spaces, as
      # in epistrophe, so a code span blanked before the scan cannot weld two
      # words into a phrase.
      #
      # The window is a lazy walk of word steps in an atomic group, so
      # nothing backtracks, and it counts Unicode words, since `\w` is
      # ASCII in Ruby. Each gap in the walk is capped at 80 non-word
      # characters and refuses to cross into a list item or a table row:
      # a blanked code fence, a rule of dashes or a bullet is a wall, not a
      # step. The repeat sits in a lookahead so the match, and the excerpt,
      # is the first occurrence alone rather than the whole span; the
      # suggestion says so. The repeat may not open on a quote mark, a
      # backtick, an emphasis marker, a hyphen or a table bar: a quoted
      # self-repeat is deliberate, and "re-shared" is not "shared". One
      # backreference per word so either occurrence may be hard-wrapped.
      #
      # Low confidence, on the maintainer's reading of its hits in the
      # engineering register: a technical document repeats a three-word
      # phrase on purpose, so the reader sees a thing named the same way
      # again, and the pattern cannot tell that from a phrase reused for
      # no reason.
      pattern: /(?<![\p{Word}'’-])
                (?=(?:[\w'’-]+(?:[ \t ]{1,2}|\r?\n(?![ \t ]*\r?\n)[ \t ]{0,4})){0,2}[a-z]{6,}(?![\w'’-]))
                ([a-z][\w'’-]{3,})(?:[ \t ]{1,2}|\r?\n(?![ \t ]*\r?\n)[ \t ]{0,4})
                ([a-z][\w'’-]{3,})(?:[ \t ]{1,2}|\r?\n(?![ \t ]*\r?\n)[ \t ]{0,4})
                ([a-z][\w'’-]{3,})\b
                (?=(?>(?:(?!\r?\n[ \t]*(?:[-*+•|]|\d+[.)])[ \t])\P{Word}){1,80}\p{Word}+){0,400}?
                   (?:(?!\r?\n[ \t]*(?:[-*+•|]|\d+[.)])[ \t])[^\p{Word}"“‘'`*|-]){1,80}
                   \1(?:[ \t ]{1,2}|\r?\n(?![ \t ]*\r?\n)[ \t ]{0,4})
                   \2(?:[ \t ]{1,2}|\r?\n(?![ \t ]*\r?\n)[ \t ]{0,4})
                   \3\b)/x,
      message: "Three-word phrase that comes back within a few hundred words -- a model reusing its own output.",
      suggestion: "This is the first use and the repeat is ahead. Reword the repeat, unless the phrase is a term the reader needs to see again.",
      examples_bad: [
        "The shortest honest answer that came out of the review was a list.\n\nWhen you write back, the shortest honest answer you can send is the list.",
        "We keep a shared review checklist in the repo, and it is short. Everyone who opens a pull request edits the shared review checklist first.",
        # A hard-wrapped first occurrence.
        "We keep a shared review\nchecklist in the repo. Everyone edits the shared review checklist first.",
        # The last word inside the window.
        "We keep a shared review checklist. #{"word " * 399}The shared review checklist is short."
      ],
      examples_ok: [
        # Function words fall out on length.
        "In order to ship we cut scope, and in order to ship again we cut it more.",
        # Four-letter words alone are not enough; one word must be six letters, letters only.
        "It would have been better, and it would have been faster.",
        "It couldn't have been worse, and it couldn't have been better.",
        "We saw every top-ten list here, and every top-ten list there.",
        # Proper nouns and Title Case headings fall out on case.
        "Grand Central Station has one, and Grand Central Station wants two.",
        "Incident Response Plan\n\nThe Incident Response Plan covers the first hour.",
        # The repeat is beyond the window, in words, in non-ASCII words, or past a wall of dashes.
        "We keep a shared review checklist. #{"word " * 400}The shared review checklist is short.",
        "We keep a shared review checklist. #{"слово " * 400}The shared review checklist is short.",
        "We keep a shared review checklist.\n\n#{"-" * 100}\n\nThe shared review checklist is short.",
        # A quoted repeat is deliberate, whatever the quote mark.
        "The shared review checklist is new. He wrote \"shared review checklist\" on the board.",
        "The shared review checklist is new. He wrote 'shared review checklist' on the board.",
        "The shared review checklist is new. He wrote `shared review checklist` on the board.",
        # A different word form is a different phrase, and so is a hyphenated compound.
        "The shared review checklist grew, and then both shared review checklists grew.",
        "The auto-generated review checklist was long. The hand-generated review checklist was longer.",
        "We use a shared review checklist daily. Nobody re-shared review checklist edits.",
        # A run of spaces where the scan blanked a code span does not weld a phrase.
        "We keep a shared          review checklist here. Everyone edits the shared review checklist first.",
        # List items and table rows are furniture, not prose.
        "- shared review checklist covers pull requests\n- shared review checklist covers deploys",
        "1. Update the shared config file.\n2. Restart the shared config file watcher.",
        "| Task | Status |\n|---|---|\n| A | needs manual review |\n| B | needs manual review |"
      ],
      rationale: "A model reuses a phrase it has just minted because its own recent output is " \
                 "the likeliest continuation, so the same three words turn up again a few " \
                 "paragraphs on, doing no new work. Terms of art repeat too, and the pattern " \
                 "cannot tell a coined phrase from a name, so the rule is low confidence."
    ),
    Rule.new(
      id: "did-not-x-did-not-y",
      category: "cadence",
      severity: "warning",
      confidence: "high",
      pattern: /\b(?:did\s+not|didn't)\s+[\w'-]+(?:,?\s+(?:and\s+)?(?:did\s+not|didn't)\s+[\w'-]+)+/i,
      message: '"did not X, did not Y" chain (%{count} items) reads as AI cadence.',
      suggestion: "Cut the chain or make it one plain sentence.",
      count_group: /\b(?:did\s+not|didn't)\b/i,
      examples_bad: ["She didn't flinch, didn't blink, didn't look away."],
      examples_ok: ["He didn't know the answer."],
      rationale: "Repeated negated-verb parallelism is a signature model cadence."
    ),
    Rule.new(
      id: "from-x-to-y-chain",
      category: "cadence",
      severity: "warning",
      confidence: "high",
      # Two or more "from X to Y" spans in a row, comma-separated: "from
      # private notes to shared files, from personal memory to team context".
      # Each span is "from", one to three words, "to", one to three words; the
      # comma between spans is the evidence of authored parallelism, as in
      # no-x-no-y, so a chain never crosses a sentence boundary. Every operand
      # must open with a letter, so a list of ranges ("from 1990 to 1995, from
      # 1997 to 2001", "from 9 to 5") is not a chain. The last span is bounded
      # too: its Y must run into punctuation, a conjunction or preposition, a
      # wh-word, or the end of the text, so the excerpt never carries the
      # opening of the next clause.
      #
      # Two human shapes share the surface and are skipped. The relay, where
      # each span starts where the last one ended ("from the egg to the worm,
      # from the worm to the fly"), traces a sequence: the second "from"
      # repeating the first "to" drops the note. The reduplication, "from
      # hummock to hummock, from root to root", describes motion: a span whose
      # two ends are the same words drops it. Both backreferences must close
      # on a whole operand, so "work-life" is not a relay of "work" and "code
      # review" is not a reduplication of "code".
      #
      # A list of concrete mappings ("from MySQL to Postgres, from Redis to
      # Memcached") has the same surface and flags. That is an accepted cost:
      # the shape is one hit in 2.4M words of Hacker News, and the note says
      # what to check.
      pattern: /\bfrom\s+(?=[a-z])(?:[\w'-]+\s+){1,3}to\s+(?=[a-z])(?:[\w'-]+\s+){0,2}[\w'-]+
                (?:,\s+(?:and\s+)?from\s+(?=[a-z])(?:[\w'-]+\s+){1,3}to\s+(?=[a-z])(?:[\w'-]+\s+){0,2}[\w'-]+)+
                (?=[^\w\s'-]|\s+(?:and|or|but|in|on|at|by|with|within|over|across|as|when|while|which|that|so|because|what|how|why|who)\b|\s*\z)/ix,
      message: '"from X to Y, from X to Y" chain (%{count} spans) reads as AI cadence.',
      suggestion: "Keep one span, or name the things instead of sweeping across them.",
      # Span heads only, so a "from" inside an operand is not a span.
      count_group: /(?:\A|,\s+(?:and\s+)?)from\b/i,
      skip: [
        # The relay: "to the worm, from the worm".
        /\bto\s+(?:[\w'-]+\s+){0,2}([\w'-]+),\s+(?:and\s+)?from\s+(?:[\w'-]+\s+){0,2}\1(?![\w'-])/i,
        # The reduplication: "from hummock to hummock".
        /\bfrom\s+(?:the\s+)?((?:[\w'-]+\s+){0,2}[\w'-]+)\s+to\s+(?:the\s+)?\1(?=,|\s*\z)/i
      ],
      examples_bad: [
        "The change is the move from scattered notes to one shared file, from habit to written rules, from solo effort to a team that can carry it.",
        "We went from guessing to measuring, from hoping to knowing.",
        "The plan takes them from the pilot to the rollout, and from the memo to the audit.",
        # The last span may run into a clause, as long as a joining word starts it.
        "We went from guessing to measuring, from hoping to knowing in a single quarter.",
        # Not a relay: "work-life" is not "work".
        "We went from rest to work, from work-life balance to burnout.",
        # Not a reduplication: "code review" is not "code".
        "We moved from code to code review, from guessing to measuring.",
        # A "from" inside an operand is not a span head.
        "The shift from revenue from ads to revenue from subscriptions, from hoping to knowing."
      ],
      examples_ok: [
        "The train runs from Boston to New York.",
        # Pride and Prejudice (Austen, public domain): the relay.
        "it jumps from admiration to love, from love to matrimony, in a moment.",
        # Walden (Thoreau, public domain): the reduplication.
        "jumping from hummock to hummock, from willow root to willow root, when the wild river valley",
        # A span longer than three words on either side is a clause, not an item.
        "He drove from the coast to the mountains in a day, and from there the road was easy.",
        # Two spans in separate sentences never chain.
        "She moved from Ohio to Maine. From there she wrote to him weekly.",
        # Ranges are not spans.
        "He served on the board from 1990 to 1995, from 1997 to 2001, and from 2005 to 2009.",
        "We are open from 9 to 5, from Monday to Friday."
      ],
      rationale: "Stacked 'from X to Y' spans are a model's way of gesturing at a whole " \
                 "transformation without describing any of it; each span names two poles and " \
                 "nothing between them. Human prose stacks the phrase for a sequence (each span " \
                 "picking up where the last ended) or for motion (the same word at both ends), " \
                 "and both of those are skipped. What remains is rare in careful writing; a list " \
                 "of concrete mappings (tools migrated, units converted) shares the shape and is " \
                 "the case to check before acting."
    ),
    Rule.new(
      id: "one-x-one-y",
      category: "cadence",
      severity: "warning",
      confidence: "high",
      # Three or more "one X" items in a comma chain that stands on its own:
      # "One owner, one repository, one weekly prune." or, after a colon,
      # "the setup is narrow: one reviewer, one queue, one deadline". The
      # determiner is the cadence; the comma is the evidence of authored
      # parallelism, as in no-x-no-y.
      #
      # The chain must open a sentence or follow a colon, semicolon or dash.
      # That is the narrowing that separates the drumbeat from counting: "the
      # flat has one bedroom, one bathroom, one balcony" and "add one egg, one
      # onion, one carrot" hang off a verb, and there the word is doing
      # arithmetic. Each item is "one" plus one or two letter-led words (never
      # "and"/"or"), so an enumeration over numbers is not a chain; the
      # Oxford comma is optional after the first link; a gap may cross a
      # hard-wrapped newline but never a paragraph break; and the last item
      # must run into punctuation, a joining word, or the end of the text, so
      # the excerpt never carries the opening of the next clause. The
      # distributive "one for you, one for me, one for the pot" is skipped at
      # any length, and a pair never flags: two is distribution, three is a
      # drumbeat.
      #
      # Verse keeps the shape on purpose ("One face, one voice, one habit, and
      # two persons"), and that is an accepted cost.
      pattern: /(?:^|(?<=[.!?:;—–])[ \t]{1,2})\K
                one[ \t]+(?=[a-z])[\w'’-]+(?:[ \t]+(?!and\b|or\b)(?=[a-z])[\w'’-]+)?
                ,(?:[ \t]|\r?\n(?!\s*\n))+(?:and(?:[ \t]|\r?\n(?!\s*\n))+)?
                one[ \t]+(?=[a-z])[\w'’-]+(?:[ \t]+(?!and\b|or\b)(?=[a-z])[\w'’-]+)?
                (?:(?:,(?:[ \t]|\r?\n(?!\s*\n))+(?:and(?:[ \t]|\r?\n(?!\s*\n))+)?|(?:[ \t]|\r?\n(?!\s*\n))+and(?:[ \t]|\r?\n(?!\s*\n))+)
                   one[ \t]+(?=[a-z])[\w'’-]+(?:[ \t]+(?!and\b|or\b)(?=[a-z])[\w'’-]+)?)+
                (?=[^\w\s'’-]|\s+(?:and|or|but|in|on|at|by|with|for|to|of|from|per|each|that|which|who|when|where|so|because|is|are|was|were)\b|\s*\z)/ix,
      message: '"one X, one Y, one Z" chain (%{count} items) reads as AI cadence.',
      suggestion: "Cut the chain or make it one plain sentence.",
      # Item heads only, so a "one" inside an item is not an item.
      count_group: /(?:\A|,\s+(?:and\s+)?|\s+and\s+)one\b/i,
      # The distributive frame, at any length.
      skip: [/(?:\bone\s+for\b[\s\S]*?){3}/i],
      examples_bad: [
        "The setup is deliberately narrow: one reviewer, one queue, one deadline.",
        "One owner, one repository, one weekly prune.",
        # No Oxford comma.
        "One name, one number and one date.",
        # A curly apostrophe is a word character here.
        "One team’s lead, one owner, one date.",
        # A hard-wrapped chain survives one newline.
        "One owner, one repository,\none weekly prune."
      ],
      examples_ok: [
        "One for you, one for me.",
        "One for you, one for me, one for the pot.",
        "We keep three bins: one for 2019, one for 2020, one for 2021.",
        "One of them left, and the other one stayed.",
        # After a verb the word is counting.
        "The flat has one bedroom, one bathroom, one balcony.",
        "Add one egg, one onion, one carrot and simmer for an hour.",
        "The season ended with one win, one loss, one draw.",
        # Essays: First Series (Emerson, public domain): not at a clause start.
        "Not for nothing one face, one character, one fact, makes much impression on him",
        # Items in separate sentences never chain.
        "One person wrote it in the morning. One person read it after lunch. One person filed it at the end of the day.",
        # A paragraph break ends the chain.
        "He carried one bag, one coat,\n\nOne question remained unanswered."
      ],
      rationale: "A drumbeat of 'one' items is a model's way of making a setup sound " \
                 "spare and inevitable; the word does no counting, it sets a rhythm. " \
                 "The chain has to stand on its own, at a sentence start or after a " \
                 "colon, because after a verb the word is counting and the shape is " \
                 "ordinary. Careful writers distribute in pairs and rarely stack three."
    ),
    Rule.new(
      id: "and-what-it-should",
      category: "closer",
      severity: "warning",
      confidence: "high",
      # The elliptical tail: "List what the assistant knows about the client,
      # and what it should." The second "what" clause borrows its verb from the
      # first and ends on a bare modal or a negated auxiliary, so the sentence
      # closes on a contrast it never states. The comma, the conjunction, and
      # the full stop right after the modal are all required; "and what it
      # should do" is a complete clause and does not flag. The affirmative
      # copula and do-verb ("and what he does.", "and what it is.") are left
      # out: those are complete clauses with a main verb, not ellipsis. A
      # question mark is left out too, because an interrogative licenses the
      # ellipsis ("what does it cover, and what doesn't it?"). Gaps may cross
      # a hard-wrapped newline but never a paragraph break.
      pattern: /,(?:[ \t]|\r?\n(?!\s*\n))+(?:and|but|or)(?:[ \t]|\r?\n(?!\s*\n))+what(?:[ \t]|\r?\n(?!\s*\n))+(?:it|they|you|we|he|she|one|i)(?:[ \t]|\r?\n(?!\s*\n))+
                (?:(?:should|could|would|must|can|will|might|may)(?:(?:[ \t]|\r?\n(?!\s*\n))+not|n['’]t)?
                  |cannot|(?:does|did|is|was|has|have|had|are|were)(?:(?:[ \t]|\r?\n(?!\s*\n))+not|n['’]t))[.!]/ix,
      message: '"…, and what it should." is the AI elliptical tail.',
      suggestion: "Finish the clause, or cut it.",
      examples_bad: [
        "List what the assistant knows about the client, and what it should.",
        "List what the tool does, and what it doesn't.",
        "List what the tool does, and what it does not.",
        "Say what the team decided, but what it couldn't.",
        "List what I know about the client, and what I should.",
        "List what we cover, and what we haven't.",
        # A hard-wrapped tail survives one newline.
        "List what the model knows about the client,\nand what it should."
      ],
      examples_ok: [
        "List what the assistant knows about the client, and what it should know.",
        "He asked what it was, and what it should be called.",
        "Nobody knew what it cost or what it should.",
        "She wrote down what she saw. And what she should have seen, she added later.",
        # A main verb is a complete clause.
        "It is not what he says, but what he does.",
        "They knew what he did, and what he was.",
        # A question licenses the ellipsis.
        "Who decides what the policy covers, and what it doesn't?",
        # A paragraph break is not a comma.
        "List what the assistant knows,\n\nand what it should."
      ],
      rationale: "Ending on a bare modal makes the reader supply the verb and the " \
                 "contrast, which reads as poise in a model and as an unfinished sentence " \
                 "in a person. Careful writers finish the clause."
    ),
    Rule.new(
      id: "abstract-lives-in",
      category: "puffery",
      severity: "warning",
      confidence: "medium",
      # An abstraction given an address: "the craft that lives between the two
      # desks", "its context lives in a folder nobody else can open", "the
      # value sits in the follow-up". The subject list is closed and abstract,
      # so a person, a dog, or a house living or sitting somewhere never
      # matches, and a capitalised subject is skipped, so the messenger app
      # Signal sitting in the middle of a relay is not the figure (at the cost
      # of a sentence-initial "Context lives in", which is rare).
      #
      # Two prepositions are left out. "with" marks responsibility ("the
      # decision sits with the board"), and "at" marks a quantity ("the value
      # sits at ten million"); "at the intersection of" belongs to
      # intersection-of. Two verbs are left out too: "lies in" ("the problem
      # lies in the assumption") and "resides in" are ordinary English for
      # where a fault or an authority is, at any register.
      #
      # Medium confidence. The same shape states where information literally is
      # ("the knowledge lives in our heads", "the instructions live in the
      # README"), and a sample of pre-2022 Hacker News biased toward the
      # construction turns up a few of those per million words, all human.
      # One flag is a question; a draft that keeps giving ideas addresses
      # should be read as a warning.
      pattern: /\b(?:work|context|knowledge|answer|value|truth|problem|risk|decision|instructions?|memory|leverage|power|magic|difference|opportunity|insight|advantage|gap|signal|nuance|meaning|tension|friction|complexity|craft|skill|expertise)(?:[ \t]|\r?\n(?!\s*\n))+
                (?:that(?:[ \t]|\r?\n(?!\s*\n))+|which(?:[ \t]|\r?\n(?!\s*\n))+)?(?:lives?|lived|sits?|sat)(?:[ \t]|\r?\n(?!\s*\n))+(?:in|between|inside|outside|beneath|behind|under|underneath)\b/ix,
      message: "An abstraction that lives/sits somewhere is an AI figure.",
      suggestion: "Say who does the work, or where the thing actually is.",
      # A capitalised subject is a proper noun.
      skip: [/\A[A-Z]/],
      examples_bad: [
        "The craft that lives between the two desks is where the handoff fails.",
        "Its context lives in a folder nobody else can open.",
        "The real value sits in the follow-up, not the meeting."
      ],
      examples_ok: [
        "She lives in Boston and sits between us at dinner.",
        # Responsibility, not location.
        "The decision sits with the board.",
        "The risk lives with the buyer once the goods ship.",
        # A quantity, not a location.
        "The value sits at ten million dollars a life.",
        # "on" is not in the list.
        "The knowledge lived on a server in the basement.",
        # An intervening noun breaks the figure.
        "The knowledge base lived in the basement.",
        # A proper noun.
        "Signal sits in the middle of the relay.",
        # "lies in" is ordinary English for where a fault is.
        "The problem lies in the assumption.",
        "He put the answer in the margin and sat between the two of them."
      ],
      rationale: "Giving an idea a location ('the value sits in', 'the work lives " \
                 "between') lets a writer sound precise about where something is without " \
                 "saying who does it or what it is. Models reach for it constantly, but " \
                 "people use the same shape to say where information literally is, so " \
                 "one flag is a question; a draft that keeps giving ideas addresses should " \
                 "be read as a warning."
    ),
    Rule.new(
      id: "the-x-is-the-x",
      category: "cadence",
      severity: "error",
      confidence: "high",
      # The repeated-head equative: "the reason it holds up is the reason the
      # other half happens", "the problem with A is the problem with B". The
      # same abstract head noun sits on both sides of the copula, caught by a
      # backreference, so the sentence equates two things by declaring them
      # the same kind of thing.
      #
      # The noun list is closed and holds only heads that cannot name a
      # specific object: reason, problem, question, lesson and their kin.
      # "key", "cost", "value", "unit", "fix" and the like are out, because
      # "the key to the front door is the key on the red fob" is an identity
      # statement that tells the reader something. The clause between the
      # two heads is capped at fifty characters and may not hold a comma,
      # semicolon or colon, so the two heads sit in one clause and an earlier
      # "the cost was low, but shipping is the cost" never pairs; it may
      # cross a hard-wrapped newline. The second head must be followed by a
      # preposition, determiner, quantifier, pronoun, plural noun, or
      # punctuation, so a compound ("the answer key") is not a repeat. The
      # bare form ("the reason is the reason we came") and the contracted
      # negation ("isn't the reason") both count. The sentence-initial
      # capital is not required, so "and the reason … is the reason …"
      # flags too.
      pattern: /\bthe\s+(#{THE_X_HEADS})\b
                (?:[^.!?;:,\n]|\r?\n(?!\s*\n)){1,50}?\bis(?:n['’]t|\s+not)?\s+the\s+\1
                (?=[,.;:!?]|\s+(?:of|for|with|in|on|to|at|behind|about|that|which|why|here|there|the|a|an|this|these|those|my|our|your|their|its|his|her|it|they|we|you|i|he|she|every|each|most|many|some|any|no|nobody|everyone|people|[a-z]+s)\b)/ix,
      message: '"The X … is the X …" equates by repeating the head noun.',
      suggestion: "Say what the second thing is, not that it is the same kind of thing.",
      examples_bad: [
        "The reason it holds up is the reason the other half happens.",
        "The problem with the tool is the problem with the team.",
        "In practice the question for them is not the question for us.",
        "The problem with the tool isn't the problem with the team.",
        # The bare form.
        "The reason is the reason we came.",
        # A quantifier or a plural noun may follow the second head.
        "The reason people stay is the reason people leave.",
        "The problem with onboarding is the problem every team has.",
        "The lesson from the outage is the lesson most teams skip.",
        # A hard-wrapped clause survives one newline.
        "The reason\nit holds is the reason it fails."
      ],
      examples_ok: [
        "Rain is the reason we stayed home.",
        "Its cost is the reason we came late.",
        # Across a sentence boundary is two sentences.
        "The reason is simple. It is the reason we left.",
        # A compound noun is not a repeated head.
        "The answer to the first question is the answer key, not a guess.",
        # A semicolon or a comma is a boundary: the heads must share a clause.
        "Process is the issue; community process is the issue we can fix.",
        "The cost was low, but shipping is the cost we forgot.",
        "The reason was never clear, but timing is the reason it failed.",
        # Concrete heads are identity statements, not tautologies.
        "The key to the front door is the key on the red fob.",
        "The cost of shipping is the cost of the box plus postage."
      ],
      rationale: "Repeating the head noun across the copula asserts an identity between " \
                 "two things while naming neither; it sounds like a diagnosis and " \
                 "delivers a tautology. Careful writers say what the second thing is."
    ),
    Rule.new(
      id: "the-x-is-not-the-x",
      category: "cadence",
      severity: "warning",
      confidence: "medium",
      # The negated twin of the-x-is-the-x with any head noun: "the job you
      # applied for is not the job you will do", "the one you want is not the
      # one that runs the studio". The same noun sits on both sides of a
      # negated copula, caught by a backreference, and a clause on either side
      # splits it into two things the sentence never tells apart. The
      # repetition is the tell: a writer who knew what separates the two would
      # name it instead of mirroring the noun.
      #
      # The narrowings are structural. The clause between the two heads is
      # capped at fifty characters and may not hold sentence punctuation, a
      # comma, semicolon or colon, so the heads share one clause. The second
      # head may not be followed by "of", which names the difference ("the
      # voice was not the voice of her brother"), and "not the same X" never
      # matches because "same" sits between "the" and the head. "same" is not
      # a head either. The-x-is-the-x's abstract heads are skipped, since that
      # rule already reports their negated form.
      pattern: /\bthe#{WRAP_GAP}+(?!(?:#{THE_X_HEADS}|same)\b)([[:alpha:]]{2,})\b
                (?:[^.!?;:,\n]|\r?\n(?!\s*\n)){0,50}?
                \b(?:is|are|was|were)(?:n['’]t|#{WRAP_GAP}+not)#{WRAP_GAP}+the#{WRAP_GAP}+\1\b
                (?!['’-]|#{WRAP_GAP}+of\b)/ix,
      message: '"The X … is not the X …" splits one noun in two and names neither half.',
      suggestion: "Name the thing you mean; say what separates it from the other.",
      examples_bad: [
        "The job you applied for is not the job you will do.",
        "Agencies staff two kinds of lead, and the one you need is not the one who pitches.",
        "The customer who signs the contract isn't the customer who uses the product.",
        "The meeting on the calendar was not the meeting that mattered.",
        "The ones who ship first are not the ones who ship well.",
        # A hard-wrapped clause survives one newline.
        "The hire you need\nis not the hire the board will pitch."
      ],
      examples_ok: [
        # "of" after the second head names the difference.
        "The voice behind the door was not the voice of her brother.",
        # "the same X" is an identity statement.
        "The captain on the bridge tonight isn't the same captain who hired me.",
        "The same caution is not the same thing as fear.",
        # Different heads.
        "The bug in staging is not the cause of the outage.",
        # A sentence boundary splits the clause.
        "The plan was ready. It is not the plan we drew up.",
        # A comma is a boundary: the heads must share a clause.
        "The build passed, and it is not the build we ship.",
        # A paragraph break ends the frame.
        "The draft was long\n\nand it is not the draft we sent."
      ],
      rationale: "Repeating one noun on both sides of 'is not' splits it into two things " \
                 "without saying what tells them apart. It sounds like a distinction and " \
                 "withholds it, so the reader has to read on to learn which one is meant. " \
                 "People write the shape when the noun really is one thing seen twice, " \
                 "which is why the confidence is medium."
    ),
    Rule.new(
      id: "same-determiner-chain",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # The quiet cousin of one-x-one-y and no-x-no-y: three or more items in
      # a comma chain that all open on the same determiner or quantifier,
      # caught with a backreference: "every faculty, every thought, every
      # emotion", "your inbox, your calendar, your task list", "more work,
      # more meetings, more email". "one" and "no" are left to their own
      # rules. The narrative possessives (my, his, her, their, its) are left
      # out: "his fame, his position, his life" is every novelist's, and it
      # doubled the human rate. Ships at info because this is a rhetorical
      # device humans own too, Emerson above all; a model uses it the way it
      # uses the others, as a default cadence, and several in one draft is
      # the tell. The Oxford comma is optional after the first link, a gap may
      # cross a hard-wrapped newline but never a paragraph break, and the last
      # item must run into punctuation, a joining word, a modal or common
      # verb, or the end of the text. A verb or adverb the list does not know
      # can still be swallowed as the last item's second word ("every deploy
      # today"); the count is right and the over-reach is one word. The
      # letter-led guards are case-sensitive on purpose: under /i they would
      # let "New York, New Jersey, New Hampshire" through as a chain.
      pattern: /\b(every|each|your|our|more|less|fewer|same|any|another|zero|new|real|true)[ \t]+(?-i:(?=[a-z]))[\w'’-]+(?:[ \t]+(?!and\b|or\b)(?-i:(?=[a-z]))[\w'’-]+)?
                ,(?:[ \t]|\r?\n(?!\s*\n))+(?:and(?:[ \t]|\r?\n(?!\s*\n))+)?
                \1[ \t]+(?-i:(?=[a-z]))[\w'’-]+(?:[ \t]+(?!and\b|or\b)(?-i:(?=[a-z]))[\w'’-]+)?
                (?:(?:,(?:[ \t]|\r?\n(?!\s*\n))+(?:and(?:[ \t]|\r?\n(?!\s*\n))+)?|(?:[ \t]|\r?\n(?!\s*\n))+and(?:[ \t]|\r?\n(?!\s*\n))+)
                   \1[ \t]+(?-i:(?=[a-z]))[\w'’-]+(?:[ \t]+(?!and\b|or\b)(?-i:(?=[a-z]))[\w'’-]+)?)+
                (?=[^\w\s'’-]|\s+(?:and|or|but|in|on|at|by|with|for|to|of|from|per|than|that|which|who|when|where|so|because|is|are|was|were|will|would|can|could|should|must|may|might|has|have|had|do|does|did|all|every|each|need|needs|make|makes|bring|brings|matter|matters|today|now|then|here|there)\b|\s*\z)/ix,
      message: 'Repeated-determiner chain (%{count} items) reads as AI cadence.',
      suggestion: "Cut the chain or make it one plain sentence.",
      count_group: /(?:\A|,\s+(?:and\s+)?|\s+and\s+)(?:every|each|your|our|more|less|fewer|same|any|another|zero|new|real|true)\b/i,
      examples_bad: [
        "It touches every file, every branch, every deploy.",
        "You get more work, more meetings, and more email.",
        "Your inbox, your calendar, your task list.",
        # No Oxford comma.
        "It touches every file, every branch and every deploy.",
        # A chain as the subject of a clause.
        "Every test, every lint, every build must pass.",
        "You get more work, more meetings, and more email every day.",
        # A hard-wrapped chain survives one newline.
        "Every file, every branch,\nevery deploy."
      ],
      examples_ok: [
        "Every file and every branch was checked.",
        # Two items is a pair, not a chain.
        "Every file, every branch.",
        # The determiner must repeat; a mixed list is a list.
        "Every file, each branch, and some deploys.",
        "We bought more bread, some milk, and a dozen eggs.",
        # A paragraph break ends the chain.
        "Every file, every branch,\n\nEvery deploy was checked twice.",
        # Narrative possessives are left out.
        "His coat, his hat, his gloves.",
        # Proper nouns are not a chain.
        "We visited New York, New Jersey, and New Hampshire."
      ],
      rationale: "A comma chain of items opening on the same determiner is a drumbeat, " \
                 "and a model falls into it as a default cadence. It is also a device " \
                 "careful writers use on purpose, so one is a question, not a verdict; " \
                 "when a draft carries several, read the family as a warning."
    ),
    Rule.new(
      id: "dont-verb-it",
      category: "false-correction",
      severity: "warning",
      confidence: "high",
      pattern: /\b(?:don't|do\s+not)\s+(\w+)\s+it\b[^.!?]*[.!?]\s*\1\s+it\b/i,
      message: '"Don\'t X it. X it Y." reframing is a stock LLM move.',
      suggestion: "Drop the fake reframe and state the claim once.",
      examples_bad: ["Don't call it luck. Call it preparation."],
      examples_ok: ["Don't do it now."],
      rationale: "The negate-then-rename couplet almost never occurs in unforced human prose."
    ),
    Rule.new(
      id: "sit-with-that",
      category: "reader-address",
      severity: "warning",
      confidence: "high",
      # Two branches. The deictic object is the tic anywhere in a sentence, so
      # "sit with that/this/it" needs no anchor. Anything else needs the
      # sentence-initial imperative, which is where the tic lives and where the
      # ordinary companion sense ("come and sit with me") mostly is not.
      # Widened from that|this|it|the+word, which both missed the bare abstract
      # object ("sit with uncertainty") and flagged "sit with the baby".
      pattern: /\bsit\s+with\s+(?:that|this|it)\b
                |(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)(?:but\s+|and\s+|now\s+|so\s+|just\s+)?
                 sit\s+with\s+\S/ix,
      message: '"Sit with that/the discomfort" is therapized LLM filler.',
      suggestion: "Cut it, or say what you actually want the reader to do.",
      examples_bad: [
        "Just sit with that for a moment.",
        "Sit with uncertainty for a while.",
        "Sit with the discomfort before you answer.",
        "The numbers were worse than that. Sit with what they imply."
      ],
      examples_ok: [
        "They sit with their families at dinner.",
        "Come and sit with me on the porch.",
        "I sat with the baby until she slept."
      ],
      rationale: "The 'sit with X' imperative is a model comfort tic, rare in real argument. " \
                 "The object does not matter: the tic is telling the reader to dwell instead " \
                 "of giving them something to dwell on. The sentence-initial imperative does " \
                 "flag the plain companion sense (\"Sit with the baby while I run out\"), " \
                 "which is accepted."
    ),
    Rule.new(
      id: "hold-onto-that",
      category: "reader-address",
      severity: "warning",
      confidence: "high",
      # Sentence-initial imperative only. Past tense and subordinate clauses
      # ("she held on to that letter", "if you hold onto that phrase") are a
      # different construction, not the tell. Everything AFTER that/this is
      # unconstrained on purpose, which does flag the concrete-object
      # imperative ("Hold on to that rope") -- accepted, hence warning.
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)(?:but\s+|and\s+|now\s+|so\s+)?hold\s+(?:on\s+to|onto)\s+(?:that|this)\b/i,
      message: '"Hold onto that…" is a stock LLM attention cue.',
      suggestion: "Cut it; if the detail matters, use it where it matters.",
      examples_bad: [
        "Hold onto that second half, because it does more work than the first.",
        "Hold on to that for a moment.",
        "The table looked fine. Now hold onto this last figure; it changes everything."
      ],
      examples_ok: [
        "Hold that thought while I check the log.",
        "If you hold onto that phrase too long, the sentence sags.",
        "She held on to that letter for years."
      ],
      rationale: "The imperative parks a fragment against a payoff the writer has promised " \
                 "but not delivered. It fits in front of any sentence in any document, and " \
                 "real argument uses the detail again where it matters instead of asking " \
                 "the reader to carry it."
    ),
    Rule.new(
      id: "cleanly",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # Every "cleanly", by maintainer ruling. Narrower versions keyed the
      # rule to a frame -- the partition ("splits cleanly into two"), the
      # contest result ("lost cleanly") -- and each one let the next frame
      # through. The engineering idiom ("applies cleanly", "exited cleanly")
      # is flagged too: a patch that applied or a process that exited says
      # so without the adverb, and the adverb is the house style of the
      # prose this tool is pointed at.
      pattern: /\bcleanly\b/i,
      message: '"Cleanly" rates the fit or the result instead of showing it.',
      suggestion: "Cut the adverb, or say what actually lined up.",
      examples_bad: [
        "The argument splits cleanly into two parts.",
        "The new taxonomy maps cleanly onto the old one.",
        "The objection divides cleanly in half, and neither side survives.",
        "She ran a full campaign for the new seat and lost cleanly.",
        "The incumbent won cleanly in the end.",
        "The patch applies cleanly to main.",
        "The worker exited cleanly after the last job.",
        "The parts fit cleanly."
      ],
      examples_ok: [
        "The branch merged without conflicts.",
        "She wiped the counter clean.",
        "The build finished with no warnings.",
        "The worker exited with status 0 after the last job."
      ],
      rationale: "The adverb rates the join instead of showing it, and it rates before the " \
                 "reader has anything to check. Real material resists -- the leftover case, " \
                 "the item in both buckets. A writer who has met the leftovers names them."
    ),
    Rule.new(
      id: "clean-count",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # Needs a partition noun. The bare count reaches the laundry: Ulysses
      # has "four clean strokes", Jane Eyre "two clean tuckers".
      pattern: /\b(?:two|three|four|five|six|seven|2|3|4|5|6|7)\s+
                 (?:very\s+|fairly\s+|reasonably\s+|pretty\s+)?clean\s+(?:\w+\s+)?
                 (?:parts|halves|pieces|buckets|categories|groups|chunks|sections|layers
                   |camps|cases|classes|clusters|splits|steps|stages|phases|tiers|bands
                   |lanes|axes|dimensions|questions|claims|ideas|moves|jobs|roles)\b/ix,
      message: '"Two clean parts" claims a tidier division than it shows.',
      suggestion: "Name the parts and let the reader see whether they hold.",
      examples_bad: [
        "That leaves two clean buckets for the rest of the work.",
        "The job falls into three clean stages.",
        "You end up with two clean categories and a remainder nobody mentions."
      ],
      examples_ok: [
        "She wore two clean shirts that week.",
        "He cut it in four clean strokes.",
        "The kitchen had three clean plates left."
      ],
      rationale: "The count and the adjective do the same work twice: the number says the " \
                 "division is settled, the adjective says it was easy. Neither is evidence, " \
                 "and prose that has met the awkward third case rarely offers both."
    ),
    Rule.new(
      id: "cleanest-x",
      category: "self-rating",
      severity: "error",
      confidence: "high",
      # Noun list only. "The cleanest way to install the driver" and "the
      # cleanest cut of meat" are ordinary English, so "way" is admitted only
      # in front of a speech verb, and the concrete-capable nouns (cut, line,
      # version, split) are left out entirely.
      pattern: /\bcleanest\s+(?:\w+\s+){0,2}
                 (?:#{WRITERS_OWN_CONSTRUCTION_NOUNS}|comparison
                   |statement|account|argument|idea|definition|summary
                   |reading|take|point|story|explanation|distinction)\b
                |\bcleanest\s+way\s+to\s+(?:say|put|frame|state|describe|phrase|express
                   |think\s+about)\b/ix,
      message: '"The cleanest framing/way to put it…" ranks your own claim for the reader.',
      suggestion: "Drop the ranking and make the claim; the reader grades it.",
      examples_bad: [
        "The cleanest framing is that nobody was in charge.",
        "That is the cleanest way to put it.",
        "The cleanest organizing idea here is scarcity."
      ],
      examples_ok: [
        "This is the cleanest way to install the driver.",
        "She picked the cleanest room in the house.",
        "The cleanest energy source is still hydro."
      ],
      rationale: "Self-ranking: the writer tells the reader which of their own claims is " \
                 "the good one, which is the reader's job and costs nothing to assert."
    ),
    Rule.new(
      id: "clean-x",
      category: "self-rating",
      severity: "warning",
      confidence: "medium",
      # The quiet half of cleanest-x, at medium confidence because the positive
      # degree is where ordinary usage lives. "A clean separation of concerns" is
      # standard engineering English, so "separation" stays out of the list;
      # "break" is admitted only in "clean break between", never bare, because
      # "make a clean break with the past" is an idiom and not a tell.
      pattern: /\b(?:a|the|one)\s+(?:\w+\s+)?clean\s+(?:\w+\s+)?
                 (?:#{WRITERS_OWN_CONSTRUCTION_NOUNS}|distinction|through-line
                   |story|answer|argument|split|divide)\b
                |\bclean\s+(?:line|break|split)\s+between\b/ix,
      message: '"A clean abstraction / clean framing" praises the idea instead of showing it.',
      suggestion: "Cut the adjective; if it is tidy, the reader will see that.",
      examples_bad: [
        "That gives us a clean abstraction over the queue.",
        "The clean framing is that both sides were guessing.",
        "There is a clean line between advice and instruction."
      ],
      examples_ok: [
        "The design has a clean separation of concerns.",
        "He made a clean break with the past.",
        "They ran a clean campaign.",
        "The report gives a clean bill of health."
      ],
      rationale: "'Clean' in front of an idea is evaluation, not description -- it says the " \
                 "writer approves, and nothing about the idea. The same words carry a plain " \
                 "sense a regex cannot separate from the tic."
    ),
    Rule.new(
      id: "you-already-know",
      category: "reader-address",
      severity: "warning",
      confidence: "high",
      pattern: /\byou\s+already\s+know\b/i,
      message: '"You already know…" is a stock LLM rhetorical setup.',
      suggestion: "Just make the point; don't tell the reader they know it.",
      examples_bad: ["You already know how this ends."],
      examples_ok: ["Did you already send the report?"],
      rationale: "Second-person 'you already know' framing is a model tic, seldom used sincerely."
    ),
    Rule.new(
      id: "is-the-entire",
      category: "closer",
      severity: "warning",
      confidence: "high",
      pattern: /\bis\s+the\s+entire\s+(?:point|game|thing|business\s+model|deal|story)\b/i,
      message: '"X is the entire point/game/…" is an LLM emphasis tic.',
      suggestion: "State the point plainly without the superlative frame.",
      examples_bad: ["The narrow focus is the entire point."],
      examples_ok: ["She read the entire book in a day."],
      rationale: "'is the entire X' overstates for effect the way models routinely do."
    ),
    Rule.new(
      id: "the-entire-is",
      category: "closer",
      severity: "warning",
      confidence: "high",
      pattern: /\bthe\s+entire\s+(?:point|game|thing|business\s+model|deal|story)\s+is\b/i,
      message: '"The entire point/game/… is" is an LLM emphasis tic.',
      suggestion: "State the point plainly without the superlative frame.",
      examples_bad: ["The entire point is to save time."],
      examples_ok: ["The entire team is here today."],
      rationale: "The flipped 'the entire X is' opener carries the same model overstatement."
    ),
    Rule.new(
      id: "is-real-and-not",
      category: "false-concession",
      severity: "warning",
      confidence: "medium",
      pattern: /\bis\s+real,?\s+(?:and|but|not)\b/i,
      message: '"The X is real, and…" is a stock LLM concession move.',
      suggestion: "Drop the 'is real, and' scaffolding; assert the point directly.",
      # No skip: for "real estate"/"real time" -- with a word between "real"
      # and the conjunction ("is real estate, and"), the pattern's ,?\s+
      # never reaches the conjunction in the first place, so those compound
      # nouns can't produce a false positive here to begin with. A skip: for
      # them was here before and never fired; confirmed by testing every
      # phrasing it could plausibly have been guarding against.
      examples_bad: ["The risk is real, and it is growing."],
      examples_ok: ["This is real leather.", "This is real estate, and it is expensive."],
      rationale: "The pattern requires nothing about what follows the conjunction, so it fires " \
                 "on any 'is real' sentence that happens to continue with and/but/not, concession " \
                 "or not. Emerson's 'my debt to my senses is real and constant' is two predicate " \
                 "adjectives, not a both-sidesing move -- the AI cadence and the plain sentence " \
                 "are three words apart and identical on the surface. An agent reading the flag " \
                 "has the rest of the sentence to judge; the pattern alone doesn't."
    ),
    Rule.new(
      id: "real-x-real-y",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # Ships at info, not warning: the only two hits the probe found in
      # 1.28M words were both false positives, and one corpus of one
      # register is thin evidence next to honestly, which sits at warning
      # on 9.7M words across two. A doubled "real" is also defensible on
      # its own ("No real financial loss, but a real failure") in a way
      # the warning rules around it are not. The agent reading the flag
      # decides.
      #
      # "If it can trigger real API calls or hold real credentials, it needs
      # the same rigor." -- the same intensifier, said twice in one sentence,
      # each time in front of a different noun. Bare "real" is an ordinary
      # word (a real number, real time, a real problem) and cannot be flagged
      # on its own; the narrowing here is repetition, not a noun list --
      # requiring two attributive uses in one sentence, naming two different
      # things, is what tells the doubled intensifier apart from plain
      # English, and it needs no list of nouns to do it.
      #
      # "Attributive" is enforced by requiring "real" to run straight into
      # the word it modifies: a space, then a letter, with no comma or
      # conjunction between. That already keeps the predicative use out
      # ("The risk is real, and it is growing" -- its own rule, above) since
      # a predicate "real" is followed by punctuation or "and", never
      # directly by the next noun.
      #
      # A hyphen touching "real" on either side takes it out of the running:
      # "real-time" and "real-world" are compounds, one modifier, not two
      # independent uses of the intensifier, and "non-real" is a negation,
      # not the intensifier at all. (?<!-) and (?!-) drop all three.
      #
      # The second "real" must name a word the first one didn't -- a
      # backreference, so "a real risk ... that real risk" (the same thing,
      # referred to twice) is ordinary reference, not the tic. Two mentions
      # only look alike when they're both new: two different real things.
      #
      # The closed list after each "real" (REAL_X_REAL_Y_EXCLUDED_NEXT_WORD,
      # above) is the handful of fixed senses that are common in this
      # register and are never the tell, plus the function words that only
      # ever continue a predicative "is real". This gives up "real user"
      # outside "real user monitoring" and any doubled "real name"/"real
      # names" pairing that differs only by a plural -- known, deliberate
      # recall losses rather than a growing list.
      #
      # The gap between the two "real"s crosses a hard-wrapped line the same
      # way WRAP_GAP does (a newline is fine unless it opens a paragraph
      # break, PARA_BREAK, since a non-breaking space alone on the line in
      # between still reads as a blank line to the editors that emit one),
      # but never a sentence-ending mark, so the two "real"s must fall in
      # one sentence.
      pattern: /
        (?<!-)\breal(?!-)[ \t]+
        (?!(?:#{REAL_X_REAL_Y_EXCLUDED_NEXT_WORD})\b)
        (?>([a-z][\w'’-]*))\b
        (?:(?!\breal\b)[^.!?\n]|(?!#{PARA_BREAK})\r?\n){1,200}?
        (?<!-)\breal(?!-)[ \t]+
        (?!(?:#{REAL_X_REAL_Y_EXCLUDED_NEXT_WORD})\b)
        (?!\1\b)
        (?>[a-z][\w'’-]*)\b
      /ix,
      message: 'Doubled "real" ("real X … real Y") repeats the intensifier for emphasis.',
      suggestion: "Cut one 'real,' or say what actually makes each thing real -- a name, a number, a log line.",
      examples_bad: [
        "If it can trigger real API calls or hold real credentials, it needs the same rigor.",
        "The demo used real customer data and exposed real financial records to the whole team.",
        "This isn't a mockup; it hits a real database and charges a real credit card.",
        "The incident caused real financial losses and real reputational damage to the company."
      ],
      examples_ok: [
        # The second "real" must name something the first didn't.
        "The system exposes a real risk, and that real risk must be tracked.",
        # A hyphen on either side makes it a compound, not two uses.
        "The dashboard shows real-time metrics and real-time alerts.",
        # "real world" is on the closed list even unhyphenated.
        "In the real world this rarely happens, and the real world rewards patience.",
        # The math sense, both nouns.
        "The equation has two real roots and no real numbers outside that range.",
        # "real user" (monitoring) and a hyphenated compound together.
        "The tool combines real user monitoring with real-time dashboards.",
        # Two more closed-list nouns.
        "She invested in real estate and lost real money.",
        # "non-real" is a negation, not a second use of the intensifier.
        "The audit flagged real deployment risk but no non-real anomalies.",
        # Only one "real" in the sentence.
        "This is a real problem worth solving.",
        # A paragraph break -- even one where the blank line holds only a
        # non-breaking space -- ends the sentence; the two paragraphs are
        # never joined into one hit.
        "This plan needs real signoff\n \nbefore it touches real production data."
      ],
      rationale: "\"Real\" is the plainest way to say a thing isn't fake or hypothetical, and it " \
                 "only needs saying once a sentence -- naming it again in front of a second noun " \
                 "doesn't add information, it repeats the reassurance. A person defending a claim " \
                 "from two directions in the same breath writes the two facts and lets one " \
                 "\"real\" cover both."
    ),
    Rule.new(
      id: "the-punchline-is",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # Same reveal, three nouns. "honest answer" and "honest version" join
      # "punchline" because they do the identical job: rate the sentence as
      # the candid one before the reader gets it. "short version" was tried
      # and left out -- people really do offer a short version, and both the
      # "is" and the colon form of it are ordinary writing.
      pattern: /\bthe\s+(?:punchline|honest\s+(?:answer|version))\s*(?:is\b|[:?])/i,
      message: '"The punchline/honest answer is…" is a stock LLM reveal.',
      suggestion: "Deliver the point without announcing it first.",
      examples_bad: [
        "The punchline is that nobody noticed.",
        "The honest answer is that we never checked.",
        "The honest version: the deadline was never real."
      ],
      examples_ok: [
        "The punchline landed perfectly.",
        "The short version is that the cache was cold.",
        "She gave the honest answer without being asked."
      ],
      rationale: "Announcing 'the punchline', or grading your own next sentence as the honest " \
                 "one, is a model framing device, rare in real prose. The honest-answer form " \
                 "carries a second claim on top: that the sentences around it were less so."
    ),
    Rule.new(
      id: "worth-naming",
      category: "self-rating",
      severity: "warning",
      confidence: "medium",
      # Widened to optionally include a trailing "names" so the "naming
      # names" idiom is part of the matched text -- skip: checks the matched
      # text itself, and the tighter /\bworth\s+naming\b/ never captured
      # enough of "worth naming names" for the skip to ever reach it.
      #
      # The trailing lookahead hands the adverb-bearing form to
      # worth-saying-plainly, which is the same construction with a manner
      # adverb on the end and reports it at warning. Without it both rules
      # fire on one span. Cost: a mid-sentence "worth naming plainly", which
      # the other rule's sentence anchor won't reach, now goes unflagged.
      pattern: /\bworth\s+(?:naming(?:\s+names)?|flagging|separating|spelling\s+(?:it\s+)?out)\b
                (?!\s+(?:plainly|clearly|bluntly|directly|simply|outright|flatly|straight
                        |up\s+front|out\s+loud)\b)/ix,
      message: '"Worth naming/flagging…" is a stock LLM signposting phrase.',
      suggestion: "Just name the thing; skip the meta-announcement.",
      skip: [/naming names/i],
      examples_bad: [
        "One tension is worth naming here.",
        "Two failures are worth flagging before we move on.",
        "The two cases are worth separating."
      ],
      # The adverb-bearing form ("worth naming plainly") can't sit here: it
      # belongs to worth-saying-plainly, which flags it, and the cross-rule
      # check requires an ok-fixture to be clean against the whole catalog.
      # The "worth-* pair" example in rules_spec.rb pins that hand-off.
      examples_ok: ["It's worth reading twice.", "It's worth naming names in this report."],
      rationale: "'worth naming', and its siblings 'worth flagging' and 'worth separating', " \
                 "collapse two senses a regex can't tell apart: the AI " \
                 "meta-signpost announcing a point is coming ('One tension is worth naming " \
                 "here') and the plain sense of a thing worth calling or mentioning, which " \
                 "careful writers use too -- Emerson's 'the only thing worth naming to do that' " \
                 "is the latter, not the former. A flag here means the phrase is present, not " \
                 "which sense it's in."
    ),
    Rule.new(
      id: "worth-saying-plainly",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # Two branches, both sentence-initial.
      #
      # First: evaluative adjective + speech verb + manner adverb, all three
      # required. Any two occur in ordinary prose ("worth saying yes to",
      # "said plainly that"); the full stack is the signpost.
      #
      # Second: the bare imperative with the adjective dropped ("Put plainly,"
      # / "Said bluntly,"). It runs a shorter adverb list than the first
      # branch, because the explainer openers are ordinary human writing and
      # would swamp it -- "simply put" and "put simply" are common, so
      # "simply", "clearly", "directly", "straight" and "up front" are all
      # left out of this branch. "To put it bluntly" is likewise safe: the
      # anchor puts "To" where the verb has to be, so it never matches.
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)
                (?:(?:it'?s\s+|that'?s\s+)?
                   (?:worth|better|best|easier|simpler|fairer|clearer)\s+
                   (?:saying|stating|putting|naming|flagging|separating|said|stated|put
                     |spelling\s+(?:it\s+)?out)\s+
                   (?:it\s+|this\s+|that\s+)?
                   (?:plainly|clearly|bluntly|directly|simply|outright|flatly|straight
                     |up\s+front|out\s+loud)
                  |(?:put|said|stated)\s+(?:it\s+|this\s+|that\s+)?
                   (?:plainly|bluntly|flatly|outright))\b/ix,
      message: '"Worth saying plainly…" rates the sentence before the reader can.',
      suggestion: "Say the thing; if it lands plainly, the reader will notice.",
      examples_bad: [
        "Worth saying plainly, the ceiling is set by the first report.",
        "It's worth stating clearly: the data never arrived.",
        "The batch failed. Worth putting it bluntly, we lost a week.",
        "Put plainly, the ceiling is set by the first report.",
        "The review ran long. Said bluntly, nobody had read the draft."
      ],
      examples_ok: [
        "It's worth reading twice.", "The contract is worth saying yes to.",
        "She said plainly that the plan had failed.",
        "He put it bluntly and everyone understood.",
        # The explainer openers the bare branch deliberately leaves alone.
        "Put simply, gravity pulls things down.",
        "Simply put, the cache was never warm.",
        "To put it bluntly, we lost a week.",
        "He stated clearly that the plan had failed.",
        # Hard-wrapped mid-sentence: a line break is not a paragraph break.
        "the argument started long before that and\nworth saying plainly is not how it opened."
      ],
      rationale: "The sentence is about the sentence: an unsourced claim that what follows " \
                 "deserves attention, made before the reader has anything to weigh it " \
                 "against. It is also subjectless -- worth it to whom? -- and fits in front " \
                 "of any claim in any document, which is why it says nothing about this one."
    ),
    Rule.new(
      id: "not-nothing",
      category: "false-concession",
      severity: "warning",
      confidence: "high",
      # Two branches: spelled-out copula with an optional captured subject, and
      # the contracted "X's not nothing". The optional subject + skip: is the
      # load-bearing idiom -- skip: only sees matched text, so the personal
      # subjects a human litotes takes (I/he/she/we/you/they) must be inside
      # the match to be dropped there. The contracted branch captures the word
      # before 's for the same reason ("she's not nothing" must reach the
      # skip). "there" is guarded too: "there is/there's not nothing" is the
      # philosophy frame or dialect, not the closer. "not for nothing" and
      # "something and not nothing" never match at all -- the copula must sit
      # adjacent to "not nothing". Token gaps cross a hard-wrapped line but
      # never a paragraph break, so a paragraph ending "...was not" cannot weld
      # onto one starting "Nothing ...".
      pattern: /\b(?:(?:i|he|she|we|you|they|there)(?:[ \t]|\r?\n(?![ \t]*\r?\n))+)?
                 (?:am|is|are|was|were)(?:[ \t]|\r?\n(?![ \t]*\r?\n))+
                 not(?:[ \t]|\r?\n(?![ \t]*\r?\n))+nothing\b
                |\b[\w-]+['’]s(?:[ \t]|\r?\n(?![ \t]*\r?\n))+
                 not(?:[ \t]|\r?\n(?![ \t]*\r?\n))+nothing\b/ix,
      skip: [/\A(?:i|he|she|we|you|they|there)\b/i],
      message: '"…is not nothing" is a stock LLM understatement.',
      suggestion: "State the magnitude directly instead of the litotes.",
      examples_bad: [
        "We cut latency in half, and that's not nothing.",
        "Fifty basis points is not nothing.",
        "Three years of runway is not nothing.",
        "A million users is not nothing.",
        "The margin was not nothing.",
        # Hard-wrapped Markdown: same paragraph, still the tell.
        "The gain was not\nnothing, the report said."
      ],
      examples_ok: [
        "That is not enough to matter.",
        # Personal-subject litotes is a human literary move, not the closer
        # tic -- spelled out and contracted.
        "She told him he was not nothing to her.",
        "She's not nothing to me, whatever they say.",
        # "not for nothing": the intervening word breaks adjacency.
        "It was not for nothing that he trained all winter.",
        # The philosophy frame, both shapes it takes.
        "Why is there something and not nothing?",
        "There is not nothing; being persists.",
        # Dialect double negative, not the litotes.
        "There's not nothing we can do.",
        # A paragraph break never welds a match.
        "The answer was not\n\nNothing prepared us for it."
      ],
      rationale: "The 'not nothing' litotes is a recognizable model closer; the subject " \
                 "varies ('that's not nothing', 'fifty basis points is not nothing') but " \
                 "the move is the same. Personal subjects are carved out: 'he was not " \
                 "nothing to her' is a human literary litotes, not the closer."
    ),

    Rule.new(
      id: "exact-exactly",
      category: "self-rating",
      severity: "info",
      confidence: "medium",
      # Rewritten after 2.2M words of technical prose left ~111 of 125 hits
      # false. The shape was the problem, not the entries: the pattern matched
      # "exact" everywhere and subtracted an allow-list, and an open pattern
      # with a growing exception list can never close over a common word.
      # Machining and investigation prose puts "exact" in front of anything an
      # instrument reads -- diameter, pitch angle, CPU time, blade setting,
      # five threads, perpendicular, on center -- so each addition bought one
      # false positive and risked silencing the cliche sitting behind it.
      #
      # So the rule now matches the tell instead, and the tell is a small
      # closed set of frames: a demonstrative copula carrying the intensifier
      # ("that's exactly", "this is exactly the kind of"), the bare evaluative
      # complement ("exactly right"), the deictic noun ("exactly the point",
      # "the exact problem"), and a knowing verb plus a wh-word ("I know
      # exactly why"). Everything else is silent by construction rather than
      # by exception.
      #
      # Two recall losses, both deliberate. "exactly the right words" is the
      # tell and "reamed to exactly the right size" is a measurement, and they
      # differ only in their subject, which a regex cannot see -- so that
      # frame stays out unless a copula carries it. And "determined exactly
      # when" is precise where "know exactly why" is filler, so only the
      # knowing verbs take the wh-branch.
      pattern: /\b(?:
                  # "That's exactly ...", "This is exactly the kind of ...".
                  # The complement is open here, so it needs the checkable
                  # allow-list back as a guard, or the copula re-admits every
                  # measurement the rest of the rule was rewritten to drop:
                  # "That's the exact same design", "It was exactly noon".
                  # "here" and "there" are not subjects: the existential
                  # "there is exactly one solution" is a count, so checkable.
                  (?:that|this|it|these|those|which)
                    (?:'s|\u2019s|\s+(?:is|was|are|were))\s+
                    (?:the\s+)?exact(?:ly)?\b
                    (?!\s*(?:
                         (?:the\s+)?
                         (?:same|opposite|science|change|replica|cop(?:y|ies)|
                            location|coordinates|way)\b
                       |[$\d]|noon\b|midnight\b|o'?\s*clock\b
                       |(?:one|two|three|four|five|six|seven|eight|nine|ten|
                          eleven|twelve|dozen|twenty|thirty|fifty|hundred)\b
                       |(?:the\s+|a\s+|an\s+)?(?:[\w-]+\s+){0,2}
                         (?:diameter|radius|size|dimensions?|length|width|
                            height|depth|thickness|weight|mass|volume|
                            angle|pitch|temperature|pressure|speed|altitude|
                            position|distance|clearance|tolerance)\b))
                  # "exactly right", "exactly backwards"
                | exactly\s+(?:right|wrong|backwards|so)\b
                  # "exactly the point", "the exact problem"
                | exactly\s+the\s+
                    (?:point|problem|issue|reason|kind|sort|type|thing|
                       question|shape|word)\b
                | the\s+exact\s+
                    (?:point|problem|issue|reason|thing|question|shape)\b
                  # "I know exactly why this happened"
                | know(?:s|n)?\s+exactly\s+(?:why|what|how|who)\b
                | knew\s+exactly\s+(?:why|what|how|who)\b
                )/ix,
      message: '"exact/exactly" is reflexive emphasis unless it names something checkable.',
      suggestion: "Cut it, or replace with the number, name, or match it's supposed to be precise about.",
      examples_bad: [
        "That's exactly the point.", "We proved exactly the point we needed.",
        "This is exactly the kind of thing we warned about.",
        "That's the exact problem with the old system.",
        "That's exactly right.", "I know exactly why this happened."
      ],
      examples_ok: [
        "She folded it exactly the way he showed her.",
        "The bill came to exactly $42.",
        "We agreed on the exact same design.",
        "It's not an exact science.",
        "Please bring exact change for the bus.",
        "The museum built an exact replica of the ship.",
        "This is an exact copy of the original.",
        "He wanted the exact opposite of what she suggested.",
        "Rescue teams pinpointed the exact location of the wreck.",
        "GPS gave us the exact coordinates of the site.",
        "The train left at exactly noon.",
        "They agreed to meet at exactly midnight.",
        "The meeting starts at exactly 3 o'clock.",
        "She has exacting standards for her students.",
        # A measured quantity and a determined fact, pinning the two branches
        # added above. Wording follows "Turning and Boring" (1919, public
        # domain by date) and NTSB AAR-04/01 (US government work).
        "The soft jaws are bored to the exact diameter of the finished rim.",
        "Investigators could not determine the exact blade pitch angle.",
        "The bore is finished with a reamer to exactly the right size and taper.",
        "It could not be determined exactly when the fire began.",
        # The demonstrative copula leaves its complement open, so each of the
        # checkable uses is pinned again in that frame -- review found the
        # branch re-admitting the whole allow-list it was meant to replace.
        "That's the exact same design we shipped last year.",
        "These are the exact coordinates of the wreck.",
        "It was exactly noon when the whistle blew.",
        "This is the exact replica of the ship.",
        # Existential "there"/"here" carry a count, which is checkable.
        "There is exactly one solution to the equation.",
        "There are exactly 24 hours in a day.",
        "Here is the exact temperature at the time of the failure."
      ],
      rationale: "Models reach for 'exact/exactly' as filler emphasis on a claim with nothing to " \
                 "check; it earns its place only next to a number, a name, or a stated identity."
    ),
    Rule.new(
      id: "load-bearing",
      category: "borrowed-metaphor",
      severity: "warning",
      confidence: "high",
      # Two guards, both structural, over the same noun list so they can't
      # drift apart. Forward: a physical building part right after it is the
      # literal sense, checked with a negative lookahead. Backward: the
      # predicate form ("the wall is load-bearing") is literal too, but a
      # fixed-width lookbehind covering this many noun x tense combinations
      # trips a real Ruby/Onigmo lookbehind bug on some inputs (RegexpError
      # at match time, not compile time -- reproduced on em-dash's own
      # fixtures). Pulling the noun+copula into the pattern itself as an
      # optional leading group sidesteps lookbehind entirely: when present,
      # it's captured as part of the match, and skip: (which only ever sees
      # matched text, never surrounding context) drops it there instead.
      pattern: /\b(?:(?:wall|column|beam|post|pillar|joist|stud|masonry|partition|
                        structure|frame|footing|foundation|member)s?\s+
                     (?:is|are|was|were)\s+)?
                load[-\s]?bearing\b
                (?!\s+(?:wall|column|beam|post|pillar|joist|stud|masonry|partition|
                         structure|frame|footing|foundation|member)s?\b)/ix,
      skip: [/\A(?:wall|column|beam|post|pillar|joist|stud|masonry|partition|
                   structure|frame|footing|foundation|member)s?\s+
                (?:is|are|was|were)\s+load/ix],
      message: '"load-bearing" outside construction is a borrowed metaphor.',
      suggestion: "Say what the thing holds up, or what breaks without it.",
      examples_bad: [
        "That comma is load-bearing.",
        "The load-bearing assumption is that users read the docs.",
        "Half the argument rests on one load-bearing word.",
        "This paragraph is the load-bearing part of the essay.",
        "Trust was the load-bearing element of the whole deal.",
        "The qualifier is doing load bearing work here."
      ],
      examples_ok: [
        "They knocked out a load-bearing wall during the remodel.",
        "The inspector flagged a cracked load-bearing column.",
        "Steel load-bearing beams replaced the old timber.",
        "The load-bearing masonry dates to 1890.",
        "Those columns are load-bearing.",
        "The interior wall is load-bearing, so it stays.",
        "The beam is load-bearing.",
        "That stud was load-bearing, so removing it needed a header beam.",
        "Those joists were load-bearing, engineers confirmed after inspection.",
        "The masonry was load-bearing in the original 1890 structure."
      ],
      rationale: "'Load-bearing' is a construction term for a wall or column that holds up the " \
                 "structure. Models borrow it as a metaphor for anything important, which just " \
                 "restates the sentence's importance without saying what actually holds it up."
    ),
    Rule.new(
      id: "intersection-of",
      category: "borrowed-metaphor",
      severity: "warning",
      confidence: "high",
      # "at" is not load-bearing -- "explores the intersection of art and
      # technology" is the same move -- so the anchor is "the intersection of"
      # and the two guards carry the whole burden of separating the literal
      # senses. A street corner names its streets, and a street name is
      # Capitalized-then-lowercase ("Elm", "Broadway", "Highway 12"), so the
      # positive lookahead demands the next word be lowercase or an all-caps
      # acronym -- "AI", "UX", "HCI" are the metaphor's favourite operands and
      # no street is spelled that way. Geometry and set arithmetic name their
      # operands ("the two curves", "the ranges", "both key sets"), so the
      # negative lookahead drops a literal noun found within two words of
      # "of". Two words, not three, keeps "art and city streets" from reaching
      # "streets" and silencing a real hit. No /i on the whole pattern: it
      # would make [a-z] match capitals and undo the first guard, so the
      # case-insensitive parts are inline (?i:...) groups instead.
      #
      # Three additions after the rule met accident reports and reference
      # documentation, where every hit was literal and each broke a guard.
      # Airfield surfaces (runway, taxiway, apron) are as literal as a street
      # and are written lowercase, so the first guard was actively admitting
      # them. A matrix cell is the same literal sense as a set intersection,
      # so rows and columns join the geometry list. And the all-caps
      # allowance, added for "AI"/"UX"/"HCI" on the premise that no street is
      # spelled that way, was admitting American route designators. The
      # trailing (?!-\d) on that branch drops a route number ("US-27A"), and
      # one more lookahead drops a quadrant plus a house number ("NE 140th
      # Court"). Street-type nouns are deliberately NOT added to the literal
      # list: "court", "drive" and "place" are ordinary abstract nouns, and
      # the two-word window would reach them as the second operand and
      # silence "the intersection of memory and place".
      pattern: /\b[Tt]he\s+intersection\s+of\b
                (?!\s+(?:[\w-]+\s+){0,2}
                     (?i:sets?|lines?|curves?|planes?|circles?|spheres?|axes|
                         rays?|segments?|arcs?|orbits?|streets?|avenues?|
                         roads?|highways?|routes?|tracks?|corridors?|paths?|
                         boulevards?|lanes?|arrays?|lists?|ranges?|
                         collections?|keys?|vectors?|matrices|polygons?|
                         rectangles?|intervals?|data|datasets?|
                         runways?|taxiways?|taxilanes?|aprons?|
                         rows?|columns?|cells?)\b)
                (?!\s+[A-Z]{1,3}\s+\d)
                (?=\s+(?:[a-z]|[A-Z]{2,}\b(?!-\d)))/x,
      message: '"the intersection of X and Y" outside streets or geometry is borrowed positioning.',
      suggestion: "Say what the work does, or name the two things it takes from each.",
      examples_bad: [
        "Her work sits at the intersection of art and technology.",
        "Her book explores the intersection of art and technology.",
        "We operate at the intersection of AI and healthcare.",
        "The product lives at the intersection of design and engineering.",
        "At the intersection of policy and practice, nothing moves quickly.",
        "The intersection of grief and comedy is where this essay lands.",
        "The role sits at the intersection of the marketing and product teams."
      ],
      examples_ok: [
        "The accident happened at the intersection of Elm Street and Oak Avenue.",
        "Turn left at the intersection of Main and Fifth.",
        "The bus stops at the intersection of Broadway and 42nd Street.",
        "A hydrant stands at the intersection of Elm and Willow.",
        "The house sits at the intersection of Highway 12 and County Road 8.",
        "The intersection of Elm and Willow was closed for repaving.",
        "The solution lies at the intersection of the two curves.",
        "Draw a point at the intersection of the lines.",
        "The point at the intersection of two circles is equidistant.",
        "He stood at the intersection of five streets and could not choose.",
        "The village grew up at the intersection of several old roads.",
        "Snow piled up at the intersection of the roads below.",
        "Compute the intersection of the two arrays.",
        "The query returns the intersection of both key sets.",
        "The intersection of the ranges is empty.",
        # Airfield surfaces, route designators and matrix cells, each pinning
        # one of the three guards added above. Wording follows NTSB AAR-16/02,
        # AAR-14/01 and HAR-17/02 and the NASA Software Safety Guidebook
        # (NASA-GB-8719.13) -- US government works, public domain.
        "The airplane crossed the intersection of runway 13 with runway 4.",
        "Firefighters gathered near the intersection of taxiway N and taxiway F.",
        "The crash occurred at the intersection of US-27A and NE 140th Court.",
        "Traffic was heaviest at the intersection of NE 140th Court.",
        "The square at the intersection of a row and a column contains a code."
      ],
      rationale: "A street corner and a set diagram are the phrase's literal homes. Everywhere " \
                 "else it claims a position without doing the work of one: the writer sits " \
                 "between two fields and says nothing about either. Models open bios and " \
                 "pitches with it because it sounds like a thesis while committing to nothing."
    ),
    Rule.new(
      id: "impact-verb",
      category: "borrowed-metaphor",
      severity: "warning",
      confidence: "high",
      # "impact" and "impacts" are also nouns, so they only count as verbs
      # behind an auxiliary or a subject pronoun. One optional pronoun may sit
      # between the auxiliary and the verb ("does this impact the date");
      # allowing a determiner in that slot instead would swallow "will the
      # impact be permanent", so the copula lookahead below backs it up.
      # "impacted"/"impacting" are verbal on their own except for the medical
      # and soil sense: the forward lookahead catches the attributive form
      # ("an impacted wisdom tooth"), but the predicate form ("the tooth was
      # impacted") needs the noun and copula pulled into the match, because
      # skip: only ever sees matched text, never surrounding context. Same
      # reason load-bearing does it, and a lookbehind that wide trips the
      # Onigmo bug documented there. The trailing (?!-) is load-bearing too:
      # every other guard is spelled with \s+, so "will impact-test the
      # housing" walks straight past them.
      #
      # Accident reports found two holes. "to impact" was in the auxiliary
      # list as an infinitive marker, so it also matched the preposition in
      # "4 seconds prior to impact" and "time to impact"; that branch now
      # stands on its own and requires a following object. And "impacted" in
      # those reports is usually one object hitting another -- an airplane
      # impacts terrain, debris impacts a wing -- which is the collision noun
      # the rule already excludes, just on the other side of the verb, so the
      # struck-object list mirrors it.
      pattern: /\b(?:
                  (?:will|would|can|could|may|might|shall|should|must|does|
                     do|did|doesn't|don't|didn't|won't|helps?|helped)\s+
                  (?:(?:it|this|that|they|we|you)\s+)?
                  impacts?
                | to\s+impacts?
                  (?=\s+(?!and\b|or\b|but\b|in\b|on\b|at\b|of\b|for\b|from\b|
                            with\b|during\b|after\b|before\b|than\b)\w)
                | (?:it|this|that|which|he|she)\s+impacts
                | (?:they|we|you)\s+impact
                | (?:(?:tooth|teeth|molars?|bowels?|colon|fractures?|soils?)\s+
                     (?:is|are|was|were)\s+)?
                  impact(?:ed|ing)
                )\b
                (?!-)
                (?!\s+(?:be|been|is|are|was|were|of|on|has|have|had)\b)
                (?!\s+(?:tooth|teeth|molars?|wisdom|canines?|bowels?|colon|
                         stool|feces|fecal|fractures?|soils?|snow|ice|sediment|
                         gravel|earwax|cerumen)\b)
                (?!\s+(?:the\s+|a\s+|an\s+)?(?:[\w-]+\s+)?
                        (?:terrain|ground|seabed|seawall|treetops|trees?|
                           grove|thicket|hillside|embankment|berm|
                           escarpment|ridgeline|cliff|
                           runway|taxiway|apron|tarmac|guardrail|
                           fuselage|nacelle|airframe|empennage|rotor|
                           windshield|bulkhead|revetment|abutment|
                           wing|wingtip|stabilizer|landing\s+gear)\b)
                (?!\s+(?:statements?|assessments?|reports?|studies|study|
                         analys[ie]s|evaluations?|factors?|ratings?|scores?|
                         investing|investors?|funds?|bonds?|craters?|
                         wrench(?:es)?|drivers?|sockets?|printers?|sprinklers?|
                         resistan(?:t|ce)|tested|testing|velocit(?:y|ies)|
                         forces?|energy|load(?:s|ing)?|zones?|points?|players?|
                         sites?|angles?|damage|absorbers?)\b)/ix,
      skip: [/\A(?:tooth|teeth|molars?|bowels?|colon|fractures?|soils?)\s+
                (?:is|are|was|were)\s+impacted/ix],
      message: '"impact" as a verb hides which way something moved and by how much.',
      suggestion: 'Name the verb: cut, delayed, doubled, broke, raised. Or use "affected".',
      examples_bad: [
        "The outage impacted about four thousand accounts.",
        "Changing the default will impact every downstream job.",
        "How does this impact the release date?",
        "Rising rates impacted our hiring plan.",
        "The migration impacted performance across the board.",
        "This impacts every downstream job.",
        "The new policy is impacting our margins."
      ],
      examples_ok: [
        "The impact crushed the front bumper.",
        "The crater marks the point of impact.",
        "Torque the bolts with an impact wrench.",
        "The meteor impact left a ring of debris.",
        "The parachute reduces impact force on landing.",
        "The county filed an environmental impact statement.",
        "The fund runs an impact investing strategy.",
        "The journal reports a five-year impact factor.",
        "He bought an impact driver for the deck job.",
        "She is an impact player off the bench.",
        "She had an impacted wisdom tooth removed.",
        "The tooth was impacted and had to come out.",
        "The soil was impacted by years of heavy machinery.",
        "An impacted fracture heals without displacement.",
        "Will the impact be permanent?",
        "Consultants will impact-test the housing next week.",
        # One object striking another, and the preposition that was reading as
        # an infinitive. Wording follows NTSB AAR-06/03 and AAR-14/01 and the
        # Columbia Accident Investigation Board report -- US government works.
        "The airplane impacted terrain about 300 feet north of the threshold.",
        "The foam debris impacted the left wing shortly after separation.",
        "The stick shaker activated 4 seconds prior to impact.",
        "The chart plots time to impact in seconds."
      ],
      rationale: "As a verb, 'impact' reports that something changed while withholding the " \
                 "direction and the size. The specific verb -- slowed, doubled, broke -- " \
                 "carries what the sentence is missing, and 'affected' covers the rest. " \
                 "Models reach for it because it sounds consequential at no cost."
    ),
    Rule.new(
      id: "impact-noun-vague",
      category: "puffery",
      severity: "error",
      confidence: "high",
      # Only the puffed shapes: an intensity adjective, or make/have plus an
      # article. "the impact of X" is left to impact-noun-bare, which takes the
      # bare form because it is the standard word in research prose. "positive" and
      # "negative" stay out of the adjective list on purpose -- they name a
      # direction, which is more than the intensity words do. "statistically"
      # is pulled into the match as an optional leading word so skip: can see
      # it; a statistically significant impact is a finding, not puffery, and
      # skip: never sees text outside the matched span.
      pattern: /\b(?:statistically\s+)?
                (?:
                  (?:significant|real|meaningful|lasting|massive|huge|profound|
                     big|major|tremendous|enormous|outsized|considerable|
                     substantial|genuine|tangible|immense|incredible|
                     remarkable)\s+
                | (?:mak(?:e|es|ing)|made|hav(?:e|es|ing)|has|had)\s+
                  (?:a|an|real|some)\s+
                )
                impacts?\b(?!-)
                (?!\s+(?:statements?|assessments?|reports?|studies|study|
                         analys[ie]s|evaluations?|factors?|ratings?|scores?|
                         investing|investors?|funds?|bonds?|craters?|
                         wrench(?:es)?|drivers?|sockets?|printers?|sprinklers?|
                         resistan(?:t|ce)|tested|testing|velocit(?:y|ies)|
                         forces?|energy|load(?:s|ing)?|zones?|points?|players?|
                         sites?|angles?|damage|absorbers?)\b)/ix,
      skip: [/\Astatistically\s/i],
      message: '"significant/real/big impact" and "make an impact" inflate a claim without stating it.',
      suggestion: "Say what changed and by how much, or cut the sentence.",
      examples_bad: [
        "The change had a significant impact on conversion.",
        "This will have real impact for the team.",
        "The rewrite made a big impact on load times.",
        "The launch had a profound impact on morale.",
        "We want to make an impact this quarter."
      ],
      examples_ok: [
        "The study found a statistically significant impact on mortality.",
        "The impact crushed the front bumper.",
        "The helmet failed at high-impact loading.",
        "Impact-resistant polycarbonate replaced the glass.",
        "The blast impact zone extended two hundred metres.",
        "That impact rating exceeds the standard.",
        "Is this impact reversible?"
      ],
      rationale: "The adjective does the work the sentence should have done: 'significant' and " \
                 "'real' assert that a change mattered without naming it or sizing it. " \
                 "'Make an impact' is the same move with the noun left bare."
    ),
    Rule.new(
      id: "impact-noun-bare",
      category: "borrowed-metaphor",
      severity: "warning",
      confidence: "medium",
      # Two shapes, each needing its own anchor: a measuring verb in front, or
      # "of" behind. That is what keeps the collision sense clear without a
      # list of collision verbs -- "the impact crushed the front bumper" has
      # neither anchor, and "the point of impact" runs the other way round.
      # The verb stems end in \w*, not \w+: with \w+ the rule misses the bare
      # imperative "Consider the impact before you merge".
      pattern: /\b(?:
                  (?:measur|assess|consider|understand|understood|evaluat|
                     gaug|weigh|quantif|track|examin|explor|maximi[sz])\w*\s+
                  (?:the|its|their|our|this|that)\s+impacts?
                | the\s+impacts?\s+of
                )\b(?!-)
                (?!\s+(?:statements?|assessments?|reports?|studies|study|
                         analys[ie]s|evaluations?|factors?|ratings?|scores?|
                         investing|investors?|funds?|bonds?|craters?|
                         wrench(?:es)?|drivers?|sockets?|printers?|sprinklers?|
                         resistan(?:t|ce)|tested|testing|velocit(?:y|ies)|
                         forces?|energy|load(?:s|ing)?|zones?|points?|players?|
                         sites?|angles?|damage|absorbers?)\b)/ix,
      message: '"the impact of X" defers naming what actually changed.',
      suggestion: "Name the change itself, or the number that shows it.",
      examples_bad: [
        "We measured the impact of the new onboarding flow.",
        "Consider the impact before you merge.",
        "The team is still assessing the impact.",
        "The impact of the change is hard to quantify."
      ],
      examples_ok: [
        "The impact crushed the front bumper.",
        "The crater marks the point of impact.",
        "The meteor impact left a ring of debris.",
        "Crews measured the impact crater at dawn.",
        "The panel reviewed the impact assessment before the vote.",
        "Torque the bolts with an impact wrench.",
        "Will the impact be permanent?"
      ],
      rationale: "'The impact of X on Y' is the ordinary word in research and policy writing, " \
                 "not a tell. Elsewhere it postpones the sentence: the writer announces that " \
                 "an effect exists and stops before naming it."
    ),
    Rule.new(
      id: "thats-how-x",
      category: "closer",
      severity: "warning",
      confidence: "high",
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)(?:that|this)(?:'s| is)\s+how\b/i,
      message: '"That\'s how…" opening a sentence is a stock LLM aphorism closer.',
      suggestion: "Cut the closer, or replace it with the concrete result you mean.",
      examples_bad: ["That's how a review system compounds instead of drifting."],
      examples_ok: [
        "I never learned that's how the engine works.", "And that's how I met your mother.",
        # A mid-sentence use that happens to fall right after a hard-wrapped
        # line break must not read as a paragraph-opening kicker.
        "things are the way they are because\nthat is how things have to be."
      ],
      rationale: "Models end paragraphs by generalizing the point into a maxim; 'That's how X' " \
                 "is the usual hinge. Mid-sentence uses are ordinary phrasing, not the tell."
    ),
    Rule.new(
      id: "announced-takeaway",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)(?:here'?s\s+)?the\s+(?:loop|pattern|trick|lesson|takeaway|playbook|framing|insight|kicker)\b[^.!?\n]{0,60}:/i,
      message: "Colon-led takeaway label announces the lesson before making it.",
      suggestion: "Give the observation first; let the reader decide it's the takeaway.",
      examples_bad: ["The loop I'd copy: file the incident, then fix the reviewer."],
      examples_ok: [
        "The pattern repeated all week.", "The move: bishop takes rook.",
        # Mid-sentence, hard-wrapped: the label lands after a line break that
        # isn't a paragraph break, and must not read as a kicker.
        "We noticed something odd about the failures, and\nthe pattern: it only ever happened on Fridays."
      ],
      rationale: "Labelling a claim as the portable lesson does the persuading that the claim " \
                 "should be doing — a model habit borrowed from thought-leader prose."
    ),
    Rule.new(
      id: "cataphoric-teaser",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # The forward-pointing tease: "Here's what nobody tells you", "the
      # part most people get wrong". Three parts, each a closed frame. A
      # sentence-initial position, optionally opened by a forward demonstrative
      # (here's / this is; "that's what nobody understands" points backward
      # and is left alone). A noun slot: what / the part / the thing / the
      # bit / the secret. A subject that claims scarcity for the reader's
      # benefit: nobody, no one, most people, few people, hardly anyone,
      # they, people. Then up to two adverbs and a verb of telling, getting
      # wrong, talking about, admitting or noticing. The bare subject form
      # ("What nobody tells you ...") must also reach a copula or colon in
      # the same sentence, since that is what makes it a setup rather than a
      # plain report ("What nobody tells you gets forgotten."), and it may
      # not take "they": without a demonstrative in front, "what they don't
      # realize is" refers to the people the story is about, and narrative
      # says it. Read across 8.7 MB of RAID that was the one human hit.
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n|:\s+)\s*)
                (?:(?<demo>(?:\w+,?\s+)?(?:here'?s|here\s+is|this\s+is)\s+)|(?-i:(?=[A-Z])))
                (?:what|the\s+(?:part|thing|bit|secret))\s+
                (?:nobody|no[-\s]?one|most\s+\w+(?:\s+\w+)?|few\s+people|hardly\s+anyone|almost\s+(?:nobody|no[-\s]?one)|people|(?(<demo>)they|(?!)))\s+
                (?:(?:will|won'?t|don'?t|doesn'?t|actually|ever|really|never|rarely|wants?\s+to)\s+){0,2}
                (?:tells?|gets?|talks?|says?|admits?|mentions?|warns?|teach(?:es)?|explains?|notices?|realizes?|understands?|hears?)\b
                (?(<demo>)|[^.!?\n:]{0,60}?(?:\s+is\b|:))/ix,
      message: "Cataphoric teaser promises a hidden insight before giving it.",
      suggestion: "Cut the tease and state the thing itself.",
      examples_bad: [
        "Here's what nobody tells you about hiring.",
        "Here is the part most people get wrong.",
        "This is the thing they don't tell you.",
        "What nobody tells you is that the migration is the easy part.",
        "The part nobody talks about is the rollback.",
        "What most senior engineers won't admit is that the estimate was a guess.",
        "So here's what few people realize: the cache is cold on every deploy."
      ],
      examples_ok: [
        # Backward-pointing: the sentence reports, it does not tease.
        "That's what nobody understands.",
        "That is the part most people get wrong.",
        # A bare-subject sentence that never reaches a copula is a report.
        "What nobody tells you gets forgotten by lunch.",
        # Mid-sentence, the phrase is an object, not a setup.
        "I finally learned what nobody tells you about hiring.",
        # Lowercase after a hard wrap is a continuation, not a sentence start.
        "the reviewer read it and\nwhat nobody tells you is that she signed it anyway."
      ],
      rationale: "The tease sells the claim as rare knowledge before the claim exists, so the " \
                 "reader is asked to rate it before reading it. Models reach for it as an " \
                 "opener because engagement training rewards the hook."
    ),
    Rule.new(
      id: "is-is",
      category: "cadence",
      severity: "warning",
      confidence: "high",
      # No anchor needed -- the doubled copula alone scored 0 across ~1.9M words.
      # The comma is allowed because "What it is, is a mystery" grates the same
      # way. Sentence and clause punctuation still block the weld ("what it is.
      # Is that…", "here's what it is: is anyone…"), and \b on both ends keeps
      # the pattern out of "his island". \s+ needs no paragraph-break guard: a
      # false match would need a paragraph that begins with "is ".
      pattern: /\bis,?\s+is\b/i,
      message: 'Doubled copula ("is is" / "is, is") — spoken cadence on the page.',
      suggestion: "Drop the cleft and say it straight, or delete the second 'is'.",
      examples_bad: [
        "What this really is is a bet on distribution.",
        "What it is is a rounding error with a press release.",
        "What it is, is a failure of nerve.",
        "The thing is, is that nobody checked the logs."
      ],
      examples_ok: [
        # Walden: the cleft with a single copula, which is ordinary English.
        "We have heard of this virtue, but we know not what it is.",
        # Sentence and clause punctuation can't be welded across.
        "I know what it is. Is that a problem?",
        "Here's what it is: is anyone actually reading this?",
        # Both \b anchors matter -- "his island" contains the literal string "is is".
        "He sailed to his island at dawn."
      ],
      rationale: "Three things produce a doubled copula and all three read as unedited. The " \
                 "wh-cleft ('what it is is a mistake') is grammatical -- 'what it is' is the " \
                 "subject and the second 'is' is the verb -- and it is the model's version, a " \
                 "frame that stages a definition instead of asserting one, the same move as " \
                 "'the punchline is'. The NP form ('the thing is, is that') is the true double " \
                 "copula and a spoken disfluency. The third is a typo."
    ),

    Rule.new(
      id: "earns-its-place",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # The possessive is the narrowing. "earned a place on the team" and
      # "earn a place in the final" are ordinary; "earns its place" is the
      # metaphor, a thing paying for the room it takes up.
      pattern: /\b(?:earns?|earned|earning)\s+(?:its|their|his|her)\s+(?:place|keep)\b/i,
      message: '"Earns its place/keep" prices the thing instead of showing it.',
      suggestion: "Say what it does; the reader decides whether it was worth the room.",
      examples_bad: [
        "Every paragraph here earns its place.",
        "The third example earns its keep and the other two do not.",
        "That flag earned its place in the interface."
      ],
      examples_ok: [
        "She earned a place on the team that year.",
        "He earned enough to keep the lights on.",
        "The tenant paid the rent on time."
      ],
      rationale: "The phrase grades the material against an unstated budget the reader never " \
                 "saw, and it grades before showing the work, so there is nothing to check it " \
                 "against. It belongs to the same borrowed-load family as 'load-bearing': " \
                 "a building metaphor applied to a sentence."
    ),
    Rule.new(
      id: "does-a-lot-of-work",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # Two arms, both narrowed away from the ordinary sense.
      #
      # "a lot of work" needs a locative ("here", "in that sentence") because
      # the bare phrase is just a statement about effort -- she does a lot of
      # work for the shelter. The locative is what turns it into a remark
      # about a word on the page.
      #
      # "the heavy lifting" is left out entirely and only "a lot of heavy
      # lifting" is admitted: "the GPU does the heavy lifting" is ordinary
      # technical English and far commoner than the prose-criticism sense.
      pattern: /\b(?:does|do|doing|did)\s+a\s+lot\s+of\s+
                 (?:heavy\s+lifting\b|work\s+(?:here|in\s+th(?:at|is))\b)/ix,
      message: '"Does a lot of work here" grades the word instead of reading it.',
      suggestion: "Say what the word is doing, or what it hides.",
      examples_bad: [
        "That qualifier does a lot of work here.",
        "The word \"mostly\" is doing a lot of heavy lifting.",
        "\"Reasonable\" does a lot of work in that sentence."
      ],
      examples_ok: [
        "The GPU does the heavy lifting.",
        "She does a lot of work for the shelter.",
        "They did the heavy lifting on the migration."
      ],
      rationale: "The remark points at a word and rates its load without saying what the load " \
                 "is, so the reader learns that something is being smuggled but never what. " \
                 "It is the same borrowed-load metaphor as 'load-bearing', one step further " \
                 "from the building."
    ),
    Rule.new(
      id: "failure-mode-here",
      category: "borrowed-metaphor",
      severity: "warning",
      confidence: "high",
      # "here" is the whole narrowing, and it is doing a lot -- the bare "the
      # failure mode is" is ordinary engineering writing about real systems,
      # where the phrase means what it says. The deictic is what marks the
      # borrowed sense: an argument, a draft or a person named as a mechanism
      # with a characteristic way of breaking.
      pattern: /\bthe\s+failure\s+mode\s+here\s+is\b/i,
      message: '"The failure mode here is…" borrows an engineering term for an argument.',
      suggestion: "Say what goes wrong and when, without the mechanism framing.",
      examples_bad: [
        "The failure mode here is that nobody reads past the first paragraph.",
        "It reads well enough. The failure mode here is trusting the summary.",
        "The failure mode here is social, not technical."
      ],
      examples_ok: [
        "The failure mode is a stuck relay.",
        "We documented every failure mode in the valve assembly.",
        "The common failure mode here was corrosion."
      ],
      rationale: "The phrase treats a piece of writing or a person as a mechanism with a " \
                 "characteristic breakage, which sounds diagnostic and commits to nothing: " \
                 "no conditions, no frequency, nothing to check. In its home discipline the " \
                 "term earns its precision from a part that actually fails."
    ),
    Rule.new(
      id: "thats-the-tension",
      category: "closer",
      severity: "warning",
      confidence: "high",
      # Sentence-initial, only two nouns, and the noun must end the clause.
      #
      # "tradeoff" and "catch" were tried and cut: both are ordinary English
      # in this exact frame, and the anchor removes only 60% of their volume,
      # which is not enough. The surviving pair names a state of the argument
      # rather than a thing in the world, which is what makes it the tic.
      #
      # The clause-final guard is what separates the closer from an ordinary
      # sentence that happens to start the same way -- "This is the bet we
      # placed in March" keeps going, and so is not the move.
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)(?:and\s+|so\s+|but\s+)?
                 (?:that|this)(?:'s|’s|\s+is)\s+the\s+(?:tension|bet)
                 \s*(?:[.!?:;—]|\z)/ix,
      message: '"That\'s the tension/bet." names the shape instead of the thing.',
      suggestion: "State the two things pulling against each other.",
      examples_bad: [
        "That's the tension.",
        "Both readings are defensible. That's the tension.",
        "So that's the bet: cheaper now, slower later."
      ],
      examples_ok: [
        "That's the trade-off.",
        "The rope went slack and that's the tension gone.",
        "This is the bet we placed in March."
      ],
      rationale: "The sentence labels the argument's shape and stops, which reads as a " \
                 "conclusion while resolving nothing -- the reader is told a tension exists " \
                 "but not what pulls against what. It is the closer half of the same move as " \
                 "'that's the whole point', with the noun swapped for a state of play."
    ),
    Rule.new(
      id: "right-up-until",
      category: "closer",
      severity: "warning",
      confidence: "high",
      # The intensifier is the tell, not the reversal. "It works until it
      # doesn't" is an old human idiom and stays clean; stacking "right up"
      # in front of it is the model's version, and the two together are two
      # orders of magnitude rarer than either half.
      pattern: /\bright\s+up\s+until\s+it\s+(?:doesn'?t|isn'?t|stops|breaks)\b/i,
      message: '"Right up until it doesn\'t" is a stock reversal closer.',
      suggestion: "Name the point where it stops working.",
      examples_bad: [
        "The approach works, right up until it doesn't.",
        "The cache stays warm right up until it isn't.",
        "It scales fine right up until it breaks."
      ],
      examples_ok: [
        "It works until it doesn't.",
        "She stayed right up until the end.",
        "The pattern held right up until Tuesday."
      ],
      rationale: "The closer promises a reversal and withholds it: the reader is told the " \
                 "thing fails without being told when, why, or how far in. The bare idiom " \
                 "does the same, which is why only the intensified stack is flagged -- a " \
                 "writer who reaches for the longer form is reaching for the cadence."
    ),
    Rule.new(
      id: "two-things-true",
      category: "false-concession",
      severity: "error",
      confidence: "high",
      # Closed phrase, no anchor needed. The optional "both" and the optional
      # "at once" tail are the two ways the sentence is padded; the count word
      # is fixed at two, because "three things can be true" is someone
      # actually counting.
      pattern: /\b(?:two|both)\s+things\s+(?:can\s+(?:both\s+)?be|are)\s+true\b/i,
      message: '"Two things can be true" concedes the shape without conceding anything.',
      suggestion: "Say which two, and which one you think weighs more.",
      examples_bad: [
        "Two things can be true at once.",
        "Both things can be true here.",
        "Two things are true, and the second is the awkward one."
      ],
      examples_ok: [
        "Three things can be true at the same time.",
        "Two things went wrong that morning.",
        "Both statements are true and the report says so."
      ],
      rationale: "The sentence performs even-handedness and supplies none: it asserts that a " \
                 "contradiction is only apparent without naming either half or saying which " \
                 "one carries more weight. A writer who has held both claims at once can say " \
                 "what they are."
    ),
    Rule.new(
      id: "notice-what-there",
      category: "reader-address",
      severity: "warning",
      confidence: "high",
      # The self-referential half of the attention cue: the sentence points
      # at the writing rather than at anything in the world. Two frames, both
      # sentence-initial -- "notice what X did there" and the bare "read that
      # again". The bare imperative without the "there" frame is the quieter
      # half and lives in notice-what, at info.
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)
                (?:notice\s+what\b[^.!?\n]{0,40}\b(?:did|does|just\s+did)\s+there\b
                  |read\s+that\s+again\b)/ix,
      message: '"Notice what it did there" points at the writing, not the world.',
      suggestion: "Make the point; the reader saw the same sentence you did.",
      examples_bad: [
        "Notice what that argument did there.",
        "The claim moved while nobody was looking. Notice what the second clause does there.",
        "Read that again."
      ],
      examples_ok: [
        "Notice what happens when the cache is cold.",
        "I did not notice what he did there.",
        "You should read that again before signing."
      ],
      rationale: "The cue asks the reader to admire a move the sentence has just made, which " \
                 "puts the writing in the frame instead of the subject, and it grades the " \
                 "move before the reader has judged it. Where a human writes it, they are " \
                 "usually pointing at something outside the text -- a chart, a screen, a list."
    ),
    Rule.new(
      id: "notice-what",
      category: "reader-address",
      severity: "info",
      confidence: "medium",
      # The ambiguous half of the pair, and it ships at info because the
      # sentence-initial imperative is also how people point at something
      # real: "Notice what happens around Q3", "Notice what is not on the
      # list". The lookahead hands the self-referential frame to
      # notice-what-there so one span never draws two notes.
      #
      # "how" is left out. "Notice how" draws ten times the volume and half
      # of it is the imperative -- that is ordinary argument, not a tell.
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)notice\s+what\b
                (?![^.!?\n]{0,40}\b(?:did|does|just\s+did)\s+there\b)/ix,
      message: '"Notice what…" tells the reader to look instead of showing them.',
      suggestion: "Point at the thing itself, or cut the instruction.",
      examples_bad: [
        "Notice what the second paragraph leaves out.",
        "The numbers were flat all year. Notice what the summary claims instead.",
        "Notice what nobody is willing to say."
      ],
      examples_ok: [
        "Notice how the cache warms on the second request.",
        "I did not notice what he said.",
        "You will notice what is missing soon enough."
      ],
      rationale: "The imperative directs attention without carrying any, so the reader is " \
                 "told to look before being given anything to look at. Human writers use the " \
                 "same sentence to point at something outside the text -- a chart, a screen, " \
                 "a list -- which is why this is the quiet half of the pair. Treat a flag " \
                 "here as a question: is there anything to see?"
    ),
    Rule.new(
      id: "none-of-this-is-to-say",
      category: "false-concession",
      severity: "error",
      confidence: "high",
      # Only the "none of" form. Every neighbouring phrasing is ordinary
      # English by an order of magnitude -- "which is not to say", "this is
      # not to say", "that's not to say" -- and admitting any of them would
      # sink the rule. The sweeping subject is the tell: not this sentence
      # but everything above it.
      pattern: /\bnone\s+of\s+(?:this|that|the\s+above)\s+is\s+to\s+say\b/i,
      message: '"None of this is to say…" retracts an argument nobody made.',
      suggestion: "State the limit of the claim, or drop the disclaimer.",
      examples_bad: [
        "None of this is to say the approach is wrong.",
        "None of that is to say the numbers are wrong.",
        "The evidence points one way. None of the above is to say it is settled."
      ],
      examples_ok: [
        "That's not to say it was easy.",
        "Which is not to say the report was wrong.",
        "None of this means the project failed."
      ],
      rationale: "The sentence guards against a reading the text never invited, which lets " \
                 "the writer sound careful without giving anything up. The sweeping subject " \
                 "is what separates it from the ordinary hedge: it disclaims everything " \
                 "above it at once, so it can be written without knowing what that was."
    ),
    Rule.new(
      id: "if-im-being-honest",
      category: "false-concession",
      severity: "warning",
      confidence: "medium",
      # The "being honest" frame only. Plain "to be honest" and "I'll be
      # honest" are how people talk and are excluded. Medium confidence:
      # writers really do say this out loud.
      pattern: /\bif\s+(?:I['’]?m|I\s+am|we['’]?re|we\s+are)\s+(?:being\s+)?honest\b
                |\bhonestly,\s+the\s+(?:answer|truth)\b/ix,
      message: '"If I\'m being honest…" buys candor without spending anything.',
      suggestion: "Delete the preamble and say the honest thing.",
      examples_bad: [
        "If I'm being honest, the design never worked.",
        "If we're being honest, nobody read the report.",
        "Honestly, the answer is that we guessed."
      ],
      examples_ok: [
        "To be honest, I liked the first draft better.",
        "I'll be honest, the meeting ran long.",
        "Honestly, I forgot the deadline."
      ],
      rationale: "The preamble implies the surrounding text was less than honest, and it " \
                 "promises a confession that the sentence after it rarely delivers. It " \
                 "costs the writer nothing and reads as intimacy the reader did not earn."
    ),
    Rule.new(
      id: "honestly",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # The manner adverb, the way "cleanly" is the manner adverb: hung on a
      # subject that cannot be honest. Two guards, no verb list.
      #
      # Terminal position does most of the work. The adverb must close on a
      # full stop, comma, semicolon or exclamation mark, which is what keeps
      # the ordinary intensifier out -- "I honestly think", "I honestly don't
      # know" have the word mid-clause and never match. Sentence-initial
      # "Honestly," needs no guard of its own: a full stop cannot match \w+,
      # so the sentence before it can never donate its last word.
      #
      # The guard list covers the slot immediately before the adverb, which is
      # where the discourse marker lives. "And honestly," and "Quite honestly,"
      # are how people write, and both die there.
      #
      # There is no animacy test, because no regex sees animacy. "She answered
      # honestly." matches, and so does the sentence-final hedge people write
      # in casual comments ("it's beyond boring honestly"). Both are the known
      # cost of anchoring on position alone; see rationale for the rate.
      pattern: /\b(?!(?:and|but|or|nor|yet|so|then|though|although|because|if
                     |quite|more|most|very|really|pretty|fairly|too|also|just
                     |only|now|again|well|i|we|you|he|she|they|it)\b)
                \w+\b[ \t]+honestly[ \t]*(?=[.,;!])/ix,
      message: '"Honestly" in the manner slot claims good faith the reader cannot check.',
      suggestion: "Cut the adverb, or show the thing that makes it honest.",
      examples_bad: [
        "These two rows compare honestly.",
        "The numbers add up honestly.",
        "The taxonomy maps honestly, which is what the table is for.",
        "The benchmark reports honestly, which is the whole point.",
        "It reads honestly; that is what carries the piece."
      ],
      examples_ok: [
        # Mid-clause: the ordinary intensifier, and the terminal guard drops it.
        "I honestly do not know.",
        "She honestly believes it will work.",
        # The discourse marker, which the guard list drops.
        "And honestly, I forgot the deadline.",
        "Quite honestly, the meeting ran long.",
        "But honestly, nobody minded."
      ],
      rationale: "The adverb rates the good faith of the writing instead of showing anything " \
                 "the reader can check, and a table or a benchmark has no good faith to rate. " \
                 "Position is the only anchor, so ordinary English gets caught too: a dialogue " \
                 "tag (\"said Isabel honestly\") and the sentence-final hedge of casual speech " \
                 "(\"it's beyond boring honestly\"). Both are rare -- twice in 3.65M words of " \
                 "public-domain prose, ten times in 6.07M words of pre-2022 Hacker News."
    ),
    Rule.new(
      id: "honest-x",
      category: "self-rating",
      severity: "warning",
      confidence: "high",
      # The noun list is short on purpose, and the words left out are the
      # point. "An honest answer", "an honest assessment" and "an honest
      # account" are ordinary English about people -- six hits between them in
      # 6.07M words of Hacker News, every one of them a person being truthful
      # rather than a writer praising their own framing -- so they are out.
      # "man", "mistake", "living", "work" and "opinion" never went in.
      #
      # What ships is the set that only ever appears in front of the writer's
      # own construction, and none of it appears in 9.7M words of either
      # corpus. "most" and "more" are excluded from the modifier slot so the
      # superlative belongs to most-honest-x alone.
      pattern: /\b(?:an|the|one|this|that)[ \t]+(?:(?!most\b|more\b)\w+[ \t]+)?
                honest[ \t]+(?:\w+[ \t]+)?
                (?:#{WRITERS_OWN_CONSTRUCTION_NOUNS}|comparison|accounting|through-line)\b/ix,
      message: '"An honest comparison / the honest framing" praises the writing, not the thing.',
      suggestion: "Cut the adjective and make the comparison; the reader decides if it is honest.",
      examples_bad: [
        "That gives us an honest comparison of the two.",
        "The honest framing is that nobody knew.",
        "This is an honest accounting of what the delay cost.",
        "What we want is an honest mapping from one schema to the other."
      ],
      examples_ok: [
        # The idioms, which is where "honest" lives in ordinary prose.
        "He was an honest man.",
        "It was an honest mistake.",
        "She made an honest living.",
        "That is an honest day's work.",
        # A person being truthful, which is not a claim about the writing.
        "How could you expect an honest answer to a question like that?",
        # The superlative belongs to most-honest-x.
        "The most honest framing is that we guessed."
      ],
      rationale: "\"Honest\" in front of a framing or a comparison is the writer approving " \
                 "their own work, the same move \"clean\" makes one shelf over. The reader " \
                 "cannot check it and it costs nothing to assert. The narrow noun list is what " \
                 "separates it from the ordinary sense: the shipped pattern flags nothing in " \
                 "3.65M words of public-domain prose or 6.07M words of pre-2022 Hacker News."
    ),
    Rule.new(
      id: "most-honest-x",
      category: "self-rating",
      severity: "error",
      confidence: "high",
      # The superlative frame carries the tell on its own, so this noun list is
      # wider than honest-x's -- "the most honest assessment" is self-ranking
      # in a way "an honest assessment" is not. The list still has to keep out
      # the ordinary superlative about a person, which is what "the most honest
      # politician" is, so no human nouns go in. Nothing in either corpus
      # matches. "way to" gets its own branch, mirroring cleanest-x.
      pattern: /\bmost[ \t]+honest[ \t]+(?:(?!way\b)\w+[ \t]+){0,2}
                (?:#{WRITERS_OWN_CONSTRUCTION_NOUNS}|comparison
                  |accounting|assessment|appraisal
                  |reading|account|answer|version|summary|take|signal
                  |through-line)\b
               |\bmost[ \t]+honest[ \t]+way[ \t]+to[ \t]+
                (?:say|put|frame|state|describe|phrase|think[ \t]+about)\b/ix,
      message: '"The most honest framing…" ranks your own claim for the reader.',
      suggestion: "Drop the ranking and make the claim; the reader grades it.",
      examples_bad: [
        "The most honest framing is that we guessed.",
        "That is the most honest way to put it.",
        "The most honest reading of the data is duller than the headline.",
        "This is the most honest summary anyone offered."
      ],
      examples_ok: [
        # The ordinary superlative, about a person.
        "He is the most honest person I know.",
        "She is the most honest politician in the state.",
        # "way to" outside the speech verbs.
        "This is the most honest way to earn a living."
      ],
      rationale: "Self-ranking: the writer tells the reader which of their own claims is the " \
                 "candid one, which is the reader's job. The superlative also implies the rest " \
                 "of the piece was less honest, and the sentence after it never says which part."
    ),
    Rule.new(
      id: "genuinely",
      category: "self-rating",
      severity: "info",
      confidence: "low",
      # Low confidence. There is no narrowing here: the difference between
      # the tell and the real use is whether a contrast exists in the
      # surrounding argument, which no regex can see. Read in the
      # engineering register it made no hits at all, too few to decide
      # whether it belongs above low, so it stays there. Selectable
      # when a writer wants every occurrence listed back to them.
      pattern: /\bgenuinely\b/i,
      message: '"Genuinely" asserts sincerity instead of earning it (heuristic; high false-positive).',
      suggestion: "Cut the adverb. If the sentence needs it, the claim is doing the work.",
      examples_bad: [
        "This is a genuinely hard problem.",
        "The result was genuinely surprising.",
        "It's genuinely useful, and that's rare."
      ],
      examples_ok: [
        "The signature was authentic.",
        "She was pleased with the outcome.",
        "The offer turned out to be real."
      ],
      rationale: "As an intensifier the word rates the writer's sincerity rather than the " \
                 "thing described, and it can be dropped from most sentences without loss. " \
                 "It still does real work when it draws a contrast -- genuinely free against " \
                 "nominally free -- and nothing in the sentence marks which use is which, " \
                 "which is why this one runs only when you ask for it."
    ),
    Rule.new(
      id: "actually-not-x",
      category: "false-correction",
      severity: "warning",
      confidence: "high",
      # Two markers that each correct the reader, doubled up in one clause:
      # the adverb and the trailing "…, not X". Bare "actually" is not the
      # tell and is not matched, because "the build actually failed on the
      # second run" names which run and that is a fact with something behind
      # it to check.
      #
      # The narrowing is one structural constraint, not a word list: the
      # comma in front of "not" has to be the first comma of its clause and
      # has to follow a word. A writer correcting an assumption the reader
      # does hold names it first, and that setup is either a fronted clause
      # with a comma after it ("Despite the name, …") or a parenthetical
      # whose closing bracket the comma follows. No earlier comma means
      # nothing in the clause set the alternative up. A clause starts at the
      # beginning of the text, at a full stop, question mark, exclamation
      # mark, semicolon or colon, or at a line break.
      #
      # Nothing crosses a line break, so the rule cannot weld two rows of a
      # table or two items of a list into one correction. The deliberate
      # misses: a hard-wrapped correction, and a correction whose clause
      # carries an earlier comma of any kind, an apposition ("The report,
      # filed late, says the id is actually a byte string, not text.")
      # included. No pattern tells an apposition from a fronted setup, and
      # the rule would rather say nothing than guess.
      pattern: /(?:\A|(?<=[.;:!?\n]))[^.;:!?,\n]{0,200}\K
                \bactually\b[^.;:!?,\n]{0,120}(?<=[\p{Word}]),[ \t]*not\b/ix,
      message: '"Actually …, not X" corrects an assumption the text never offered.',
      suggestion: "State the fact plainly, or name the belief the correction answers.",
      examples_bad: [
        "The disclosure actually covered two incidents, not one.",
        "The identifier is actually a byte string, not text.",
        "It actually reads the file at startup, not on the first request.",
        # A colon opens a clause, so the correction after it is still the tell.
        "Note: the endpoint actually returns two fields, not one."
      ],
      examples_ok: [
        # The bare adverb, which names which run failed. Not matched.
        "The build actually failed on the second run.",
        # The setup sits in a fronted clause, so the correction answers
        # something the reader was given. The earlier comma drops both.
        "Despite the name, the identifier is actually a byte string, not text.",
        "Although the name suggests otherwise, it is actually a byte string, not text.",
        # The correction on its own, with no adverb in front of it.
        "The run that failed was the second, not the first.",
        # Negation in front of the adverb with no trailing correction. This
        # was the other candidate shape; every real instance of it carried
        # its own setup ("normally reserved but not actually registered"),
        # so it was rejected, and this fixture pins the rejection.
        "The provider was not actually billed for the usage.",
        # The correction's comma closes a parenthesis, and the assumption
        # being corrected is inside it.
        "The party actually sending the mail (which we assumed was the relay), not the sender.",
        # Two rows of a table, not a wrapped sentence. The rule never crosses
        # a line break, so it cannot join them.
        "Actually running processes\nThreads, not processes"
      ],
      rationale: "The adverb and the trailing \"not X\" both correct the reader, and a writer " \
                 "needs one or the other, never both. Doubling them marks a contrast against " \
                 "an alternative the reader was never offered: nothing said one incident, so " \
                 "\"not one\" answers nobody. The setup can also sit in the sentence before, " \
                 "which no pattern sees, so a flag on a correction that a previous sentence " \
                 "genuinely set up is the known cost."
    ),
    Rule.new(
      id: "and-thats-fine",
      category: "false-concession",
      severity: "warning",
      confidence: "medium",
      # Three narrowings, and the rule needs all of them. "and" is required:
      # bare "that's fine" is a reply people write constantly. The match must
      # open a sentence and close it, so the concessive clause -- "and that's
      # fine, but the cost is real" -- never matches.
      pattern: /(?>(?:\A|[.!?]\s+|(?<!\s)[ \t]*\n\s*\n)\s*)and\s+that['’]?s\s+(?:fine|okay|ok)\s*[.!]/i,
      message: '"And that\'s fine." grants permission nobody asked for.',
      suggestion: "Cut the closer, or say who objected and why they're wrong.",
      examples_bad: [
        "The essay is short. And that's fine.",
        "Nobody reads the appendix. And that's okay.",
        "It only handles one case. And that's fine!"
      ],
      examples_ok: [
        "That's fine. Ship it whenever.",
        "The tests are slow and that's fine for now.",
        "And that's fine, but the cost is real."
      ],
      rationale: "The closer concedes an objection instead of answering it, and the objection " \
                 "was never raised. It reads as reassurance addressed to nobody, and the " \
                 "paragraph is the same without it."
    ),
    Rule.new(
      id: "and-nothing-else",
      category: "closer",
      severity: "warning",
      confidence: "high",
      # This rule is deliberately wide, and the cost is known. There is no verb
      # list and no imperative requirement, so the only narrowing is structural
      # -- which means the pattern cannot tell a leaked instruction from the
      # ordinary English construction it borrows. "Darkness there, and nothing
      # more!" matches, and so does any sentence built the same way. That is a
      # recall-over-precision choice, not an oversight; see rationale.
      #
      # Three structural guards, each pinned by an examples_ok fixture. The
      # tail must CLOSE the sentence, so "nothing more than a rumour" and
      # "nothing else could explain it" never match. A comma must introduce
      # it, which keeps "there was nothing more to say" out. And the bare
      # "no more" branch additionally requires "and": a large share of the
      # ordinary-prose hits are the amount sense ("two years, no more",
      # "no less, no more"), and requiring the conjunction drops them without
      # losing the closer the rule is after.
      #
      # A closing quote or bracket may sit between the tail and the period so
      # a quoted sentence still matches. "?" is not accepted as the terminal
      # mark -- "and nothing more?" asks a question, a different act. Token
      # gaps cross a hard-wrapped line but never a paragraph break.
      pattern: /,(?:[ \t]|\r?\n(?![ \t]*\r?\n))+
                (?:(?:and(?:[ \t]|\r?\n(?![ \t]*\r?\n))+)?
                   nothing(?:[ \t]|\r?\n(?![ \t]*\r?\n))+(?:else|more|further)
                  |and(?:[ \t]|\r?\n(?![ \t]*\r?\n))+no(?:[ \t]|\r?\n(?![ \t]*\r?\n))+more)
                [ \t]*(?=["'”’)\]]*[.!])/ix,
      message: "Trailing \"and nothing else\" restates what the sentence already said.",
      suggestion: "Cut the tail. If the exclusion is the point, say what was excluded.",
      examples_bad: [
        "Return the JSON, and nothing else.",
        "The endpoint gives back the id, and nothing more.",
        "Reply with the number, nothing else.",
        "Print the filename, nothing further.",
        "Hand over the receipt, and no more."
      ],
      examples_ok: [
        # The tail does not close the sentence.
        "It was nothing more than a rumour.",
        "The delay was down to the weather, and nothing else could explain it.",
        # No comma introduces it.
        "There was nothing more to say after that.",
        "Nothing else matters once the deadline passes.",
        # The amount sense, which is why bare "no more" needs the conjunction.
        "The lease runs two years, no more.",
        "He asked for a fair share, no more.",
        # A question is a different act.
        "Is there anything else, or nothing more?"
      ],
      rationale: "A model told to return one thing and nothing else carries the phrasing into " \
                 "the prose it writes afterwards, where the exclusion adds nothing -- the " \
                 "sentence already named what it covers. The catch is that English has always " \
                 "used this tail, so the rule fires on careful writing too: twice in 1.92M " \
                 "words of public-domain prose, once in 461k words of pre-2022 Hacker News, and " \
                 "on every refrain in \"The Raven\". Expect to dismiss it on fiction and on " \
                 "quoted verse."
    ),
    Rule.new(
      id: "nothing-else-frag",
      category: "closer",
      severity: "warning",
      confidence: "high",
      # The same exclusion as its own sentence: "Return the JSON. Nothing
      # else." Built on the no-x-no-y-frag template -- the fragment must start
      # at a sentence boundary and the separator is at most two spaces or one
      # hard-wrapped newline, so a blanked code span cannot
      # weld two distant sentences together, and a paragraph break stops it.
      #
      # Two guards past that. The fragment must open with a capital letter,
      # and the preceding mark cannot be a semicolon: both keep out the
      # continuation sense
      # ("keep pulling; nothing more"), which is one clause, not a closer.
      # And the fragment must be the whole sentence -- "Nothing else mattered."
      # has a verb and never matches. "No more." is left out entirely; as a
      # standalone sentence it is ordinary speech, and no-x-no-y-frag already
      # takes the chained form.
      pattern: /(?<=[.!?])(?:[ \t]{1,2}|\r?\n(?!\s*\n)[ \t]*)\K
                (?:And[ \t]+nothing|Nothing)[ \t]+(?:else|more|further)[ \t]*[.!]/x,
      message: "\"Nothing else.\" as a closer restates what the sentence already said.",
      suggestion: "Cut the fragment, or fold the exclusion into the sentence before it.",
      examples_bad: [
        "Return the JSON. Nothing else.",
        "Give me the number. Nothing more.",
        "Answer with the file name. And nothing else.",
        "Print the total. Nothing further."
      ],
      examples_ok: [
        # A verb follows, so the fragment is a sentence about something.
        "The tests passed. Nothing else mattered that afternoon.",
        # The continuation sense: one clause, joined by a semicolon.
        "Keep pulling; nothing more.",
        # A paragraph break is not a sentence separator.
        "The kiln runs hot.\n\nNothing more.",
        # Moby-Dick (public domain): the lower-case continuation the capital
        # letter guard is there to exclude.
        "and so on; nothing more."
      ],
      rationale: "The fragment form of the same leaked instruction, and it reads the same " \
                 "way: a second sentence that only says the first one was complete. The " \
                 "capital letter and the whole-sentence requirement keep it off the " \
                 "continuation sense, which is where ordinary prose puts the phrase: one hit " \
                 "in 1.92M words of public-domain prose and one in 461k words of pre-2022 " \
                 "Hacker News."
    ),
    Rule.new(
      id: "puffery-words",
      category: "puffery",
      severity: "error",
      confidence: "high",
      # "nestled" alone is the literal verb as often as the puffery sense --
      # a head nestling against a shoulder, a kitten nestling into a blanket
      # -- so it requires a following in/among/between, the same shape the
      # travel-brochure cliché actually takes ("nestled in the hills").
      pattern: /\b(?:boasts\s+a\b|vibrant|nestled\b(?:\s+\S+){0,2}?\s+(?:in|among|between)\b|
                  in\s+the\s+heart\s+of\s+(?:the\s+\w+|downtown\b|(?-i:[A-Z])\w+)|
                  groundbreaking|renowned|diverse\s+array|breathtaking|
                  natural\s+beauty|indelible\s+mark|deeply\s+rooted|
                  stands\s+as\s+a\s+testament|rich\s+(?:history|cultural|heritage))/ix,
      message: "Wikipedia-style puffery word/phrase — a common AI tell.",
      suggestion: "Replace with a concrete, specific detail or cut it.",
      examples_bad: [
        "The vibrant city, nestled in the heart of the valley.",
        "A boutique hotel in the heart of Paris.",
        "A cottage nestled snugly among the pines."
      ],
      examples_ok: [
        "The city sits at the north end of the valley.",
        # Moby-Dick: "in the heart of" used as spatial/emphatic idiom, not a
        # place-description cliché — the narrow trigger requires a definite
        # or proper noun object, which this lacks.
        "You cannot sit motionless in the heart of these perils.",
        "helpless Ahab, even in the heart of such a whirlpool as that",
        # Austen, Emma: "nestled" as the physical verb, not the scene-setting
        # adjective -- no following in/among/between, so the narrowed trigger
        # leaves it alone.
        "He had nestled down his head most conveniently.",
        "The kitten nestled into the blanket."
      ],
      rationale: "Travel-brochure adjectives and phrases that models reach for and careful " \
                 "writers avoid."
    ),
    Rule.new(
      id: "stands-serves-as",
      category: "puffery",
      severity: "warning",
      confidence: "medium",
      pattern: /\b(?:stands|serves)\s+as\b|\bis\s+a\s+(?:testament|reminder)\s+to\b/i,
      message: '"stands/serves as", "is a testament/reminder to" is puffed AI framing.',
      suggestion: "Say what it does, not what it 'stands as'.",
      examples_bad: ["The bridge stands as a symbol of the era."],
      examples_ok: ["He stands at the door."],
      rationale: "The 'stands/serves as' construction inflates significance the way models do."
    ),
    Rule.new(
      id: "vital-role",
      category: "puffery",
      severity: "error",
      confidence: "high",
      pattern: /\bplays?\s+a\s+(?:vital|crucial|pivotal|significant|key|central)\s+role\b/i,
      message: '"plays a vital/crucial/… role" is a stock AI puffery phrase.',
      suggestion: "State the specific role or effect instead.",
      examples_bad: ["Sleep plays a vital role in recovery."],
      examples_ok: ["She plays a role in the new play."],
      rationale: "'plays a X role' is filler significance, a hallmark of model prose."
    ),
    Rule.new(
      id: "underscores-highlights",
      category: "puffery",
      severity: "warning",
      confidence: "medium",
      # "underscored/underscoring" are unambiguously the verb and flag bare.
      # "underscore/underscores" is also the character noun (a leading
      # underscore, snake_case docs), so those forms require a following
      # determiner/wh-word -- the frame the emphasis verb takes, which the
      # noun never precedes. That guard also skips bare-noun objects
      # ("underscores concerns about"), an accepted miss: widening the frame
      # to catch them readmits the noun sense. Token gaps cross a
      # hard-wrapped line but never a paragraph break. highlights/emphasizes
      # stay narrowed to the importance/significance frame -- both verbs are
      # too common in ordinary prose to match broadly.
      pattern: /\bunderscor(?:ed|ing)\b
               |\bunderscores?(?:[ \t]|\r?\n(?![ \t]*\r?\n))+
                 (?:a|an|the|its|his|her|their|our|your|my|this|that|these|those|what|why|how|just)\b
               |\b(?:highlights|emphasizes)\s+(?:its|the|their)\s+(?:importance|significance)\b/ix,
      message: '"underscores" as emphasis (or "highlights/emphasizes its importance") is stock AI framing.',
      suggestion: "Show why it matters rather than asserting that it does.",
      examples_bad: [
        "This underscores its importance to the field.",
        "The delay underscores the need for better tooling.",
        "The outage underscored how fragile the pipeline was.",
        "Underscoring the urgency, the board met twice.",
        "The results underscore a deeper problem with the method.",
        "The report underscores just how far behind we are.",
        "It underscores that the market has moved on.",
        "The essay highlights its importance at length.",
        "This emphasizes the significance of early testing."
      ],
      examples_ok: [
        "Replace each space with an underscore.",
        "Variable names use underscores instead of dashes.",
        "The underscore character separates words in snake case.",
        "Prefix private methods with a leading underscore.",
        "Ruby numeric literals accept underscores for readability.",
        "Two underscores mark a dunder method in Python.",
        "She highlights the key line in yellow.",
        "The paper emphasizes the method, not the results.",
        # A paragraph break never welds the noun onto the next sentence.
        "Numbers accept underscores\n\nThe next section covers floats."
      ],
      rationale: "Models reach for 'underscore' as an all-purpose emphasis verb -- findings " \
                 "underscore, outages underscore -- asserting significance without earning " \
                 "it. Sincere journalistic and academic use exists: a flag means the move is " \
                 "present, not that it's slop. The character noun never takes the verb's " \
                 "frame and stays out."
    ),
    Rule.new(
      id: "rich-tapestry",
      category: "puffery",
      severity: "error",
      confidence: "high",
      pattern: /\brich\s+tapestry\b|\btapestry\s+of\b/i,
      message: '"rich tapestry"/"tapestry of" is a signature AI cliché.',
      suggestion: "Cut the metaphor; name the actual things.",
      examples_bad: ["A rich tapestry of cultures and traditions."],
      examples_ok: ["She wove a tapestry by hand."],
      rationale: "'tapestry of' is one of the most reliable single-phrase model tells."
    ),

    Rule.new(
      id: "not-just-x-but-y",
      category: "false-correction",
      severity: "warning",
      confidence: "high",
      # Two branches, both anchored on an explicit escalation word. (1) The
      # copula escalation: "is not just/only/merely/simply/solely A … but B".
      # (2) "not because A, but because B". The escalation word is what makes
      # these safe to ship at warning -- it is a deliberate authorial move, not
      # a shape ordinary prose falls into. The bare corrective without it
      # ("is not A but B") is a separate, quieter rule: not-x-but-y.
      #
      # Interior spans stop at a paragraph break so a heading or list item
      # cannot join up with the next paragraph's "But …".
      pattern: /(?:\bis|\bare|\bwas|\bwere|\bisn['’]t|\baren['’]t|\bwasn['’]t|\bweren['’]t|
                  \bit['’]s|\bthat['’]s|\bthis\s+is|\bthese\s+are|\bthose\s+are)
                 \s+not\s+(?:just|only|merely|simply|solely)\b
                 (?:[^.!?\n]|\n(?!\s*\n))*?\bbut\b(?:\s+also\b)?
                |
                \bnot\s+because\b(?:[^.!?;\n]|\n(?!\s*\n)){1,60}?\bbut\s+because\b/ix,
      message: '"not just A, but B" is a stock AI escalation structure.',
      suggestion: "Make the claim once; drop the 'not just… but' frame.",
      examples_bad: [
        "It's not just fast, but genuinely reliable.",
        "This is not just a tool, but a partner in your workflow.",
        "It is not merely fast but reliable.",
        "The issue is not solely technical but cultural.",
        "She stayed not because it was easy, but because it was hers."
      ],
      examples_ok: [
        "He is not tired.",
        # Federalist No. 44: a real correlative conjunction joining two verb
        # phrases, not a copula predicating two things of one subject.
        "This power ought not only to be established, but ought to be established.",
        "Not only that, but they looked embarrassed.",
        "not just to acquire users, but to build something people love.",
        # A paragraph break ends the span; the next paragraph's "but" is not B.
        "He left not because of the noise\n\nbut because of the smell."
      ],
      rationale: "'X is not just A, but B' predicates two things of the same subject through a " \
                 "copula, which is the specific shape models overuse. Correlative 'not only… " \
                 "but' joining two verb phrases or clauses, without a preceding copula, is " \
                 "ordinary and common in formal human prose; requiring the escalation word " \
                 "keeps those out. The same logic covers 'not because A, but because B': the " \
                 "escalation word is what marks it deliberate."
    ),
    Rule.new(
      id: "not-x-but-y",
      category: "false-correction",
      severity: "warning",
      confidence: "medium",
      # The bare corrective: "is not A but B", no escalation word, comma or no
      # comma. Medium confidence, because the line between a corrective ("not an
      # accident but a strategy") and an ordinary concession ("not warm but the
      # fire helped") is syntactic, and a regex cannot see syntax. What is here
      # is a set of cheap narrowings that cut the worst of the noise: A is
      # capped at one word after an optional article, "so" is excluded to spare
      # the archaic "not so deep but that", degree words ("quite", "very") are
      # excluded because they open concessives, and B may not be a pronoun,
      # possessive, demonstrative, auxiliary, or quantifier.
      #
      # Those guards are a filter, not a decision procedure. They still let
      # through a concession whose second clause opens with a noun phrase
      # ("was not warm but the fire helped") or a bare lexical verb ("was not
      # perfect but got us there"), because neither is distinguishable from the
      # corrective by surface form. That is the cost of the rule and the reason
      # its confidence is medium: the agent reading the flag has the context
      # to judge, and
      # should. Do not chase these by growing the B-list -- every word added
      # silently narrows recall with nothing pinning it.
      pattern: /(?:\bis|\bare|\bwas|\bwere|\bisn['’]t|\baren['’]t|\bwasn['’]t|\bweren['’]t|
                  \bit['’]s|\bthat['’]s|\bthis\s+is|\bthese\s+are|\bthose\s+are)
                 \s+not\s+
                 (?!so\b|just\b|only\b|merely\b|simply\b|solely\b|even\b|yet\b|quite\b|very\b
                   |too\b|all\b|always\b|enough\b)
                 (?:a\s+|an\s+|the\s+)?[\w'’-]+
                 ,?(?:[ \t]|\r?\n(?!\s*\n))+but(?:[ \t]|\r?\n(?!\s*\n))+
                 (?:rather(?:[ \t]|\r?\n(?!\s*\n))+)?
                 (?!also\b|that\b|this\b|these\b|those\b|they\b|it\b|he\b|she\b|we\b|you\b|i\b
                   |his\b|her\b|their\b|its\b|my\b|your\b|our\b|there\b|then\b|still\b|now\b
                   |is\b|was\b|are\b|were\b|has\b|had\b|have\b|will\b|would\b|could\b|should\b
                   |may\b|might\b|must\b|can\b|to\b|as\b|if\b|when\b|because\b|not\b|no\b|never\b
                   |nor\b|neither\b|every\w*\b|nobody\b|none\b|some\b|somebody\b|someone\b
                   |anyone\b|anybody\b|anything\b|nothing\b|many\b|most\b|few\b)
                 (?:a\s+|an\s+|the\s+)?[\w'’-]+/ix,
      message: '"not A but B" is the bare AI corrective frame.',
      suggestion: "Make the claim once; drop the 'not… but' frame.",
      examples_bad: [
        "The delay was not an accident but a strategy.",
        "The delay was not an accident, but a strategy.",
        "The problem is not misconduct but tone.",
        "It's not a bug but a feature.",
        "That's not an accident but a strategy."
      ],
      examples_ok: [
        # Comma concessive with a pronoun subject: a contrast, not a correction.
        "He was not handsome, but he was kind.",
        # B-side pronoun: concession that continues the sentence.
        "The results are not conclusive but they point in the right direction.",
        # Archaic "not so X but that", common in 19th-century prose.
        "The stream is not so deep but that we may ford it.",
        # A capped at one word: multi-word predicates stay unflagged.
        "The evening was not particularly warm but everyone stayed late.",
        # B-side possessive, with the comma allowed.
        "The house was not large, but its garden ran clear to the river.",
        # Bare "every" on the B side, not just "everyone"/"everything".
        "It is not a bug but every case differs.",
        # A paragraph break ends the frame.
        "The result was not final\n\nBut the team moved on anyway."
      ],
      rationale: "The bare 'is not A but B' corrective is the 'not just… but' move with the " \
                 "escalation word dropped, and models reach for it constantly. It is the " \
                 "noisiest rule in the catalog by design: a loose version scored 174 hits " \
                 "before narrowing, cut to 15 here -- but not all 15 are correctives. Some " \
                 "are concessions with an elided subject (Walden's 'It was not lonely, but " \
                 "made all the earth lonely beneath it'), which no surface pattern can tell " \
                 "apart from the real thing. A flag here means 'this has the shape', not " \
                 "'this is slop'."
    ),
    Rule.new(
      id: "isnt-x-its-y",
      category: "false-correction",
      severity: "warning",
      confidence: "medium",
      # The corrective with the conjunction dropped: one clause rejects a
      # description, the next supplies the replacement through a second copula
      # ("It isn't the tool. It's the habit."). Every copula tense is covered,
      # and the two clauses may be joined by a period, semicolon, comma, or dash.
      #
      # The narrowing sits in the two complement slots, and it is lexical class
      # rather than vocabulary: neither slot may open with a pronoun, a
      # possessive, a preposition ("about" excepted, since "not about X, it's
      # about Y" is the same move), a degree word, or one of the predicate
      # adjectives that make the second clause a comment instead of a
      # replacement ("It isn't ready. It's close."). The article is matched
      # atomically so the guard cannot be skipped by backtracking past it. Those
      # guards cut a loose version from 19 hits to 4 over 889k words of
      # 19th-century fiction.
      #
      # What survives is the reason the confidence is medium. An adjective
      # outside the list
      # still slips through, and some hits are the same shape written by a
      # person -- "was not the wife; it was the children" is Conan Doyle. A flag
      # here says the sentence has the frame, not that a model wrote it.
      pattern: /(?:\b(?:is|are|was|were)\s+not
                  |\b(?:is|are|was|were)n['’]t
                  |\b(?:it|that|this|there)['’]s\s+not
                  |\b(?:they|these|those|we|you)['’]re\s+not)
                 (?:[ \t]|\r?\n(?!\s*\n))+
                 (?>(?:a\s+|an\s+|the\s+)?)
                 (?!so\b|just\b|only\b|merely\b|simply\b|solely\b|even\b|yet\b|quite\b|very\b
                   |too\b|all\b|always\b|never\b|often\b|also\b|enough\b|really\b|actually\b
                   |entirely\b|ready\b|close\b|done\b|easy\b|hard\b|clear\b|simple\b
                   |possible\b|likely\b|true\b|false\b|fine\b|good\b|bad\b|better\b|worse\b
                   |obvious\b|important\b|different\b|not\b|no\b|nothing\b|there\b|here\b
                   |what\b|who\b|how\b|why\b|when\b|where\b|because\b|i\b|me\b|he\b|him\b
                   |she\b|her\b|it\b|we\b|us\b|you\b|they\b|them\b|that\b|this\b|these\b
                   |those\b|his\b|their\b|its\b|my\b|your\b|our\b|in\b|on\b|at\b|of\b|to\b
                   |for\b|from\b|with\b|as\b|by\b|toward\b|towards\b|into\b|over\b|under\b
                   |through\b|against\b|upon\b|within\b|without\b)
                 [\w'’-]+
                 [^.!?;\n]{0,40}?
                 (?:[.!?;]|[ \t]*[—–]|,)
                 (?:[ \t]|\r?\n(?!\s*\n))+
                 (?:it|this|that|these|those|they)
                 (?:['’]s|['’]re|\s+is|\s+are|\s+was|\s+were)
                 (?:[ \t]|\r?\n(?!\s*\n))+
                 (?>(?:a\s+|an\s+|the\s+)?)
                 (?!so\b|just\b|only\b|merely\b|simply\b|solely\b|even\b|yet\b|quite\b|very\b
                   |too\b|all\b|always\b|never\b|often\b|also\b|enough\b|really\b|actually\b
                   |entirely\b|ready\b|close\b|done\b|easy\b|hard\b|clear\b|simple\b
                   |possible\b|likely\b|true\b|false\b|fine\b|good\b|bad\b|better\b|worse\b
                   |obvious\b|important\b|different\b|not\b|no\b|nothing\b|there\b|here\b
                   |what\b|who\b|how\b|why\b|when\b|where\b|because\b|i\b|me\b|he\b|him\b
                   |she\b|her\b|it\b|we\b|us\b|you\b|they\b|them\b|that\b|this\b|these\b
                   |those\b|his\b|their\b|its\b|my\b|your\b|our\b|in\b|on\b|at\b|of\b|to\b
                   |for\b|from\b|with\b|as\b|by\b|toward\b|towards\b|into\b|over\b|under\b
                   |through\b|against\b|upon\b|within\b|without\b)
                 [\w'’-]+/ix,
      message: '"isn\'t X, it\'s Y" corrects a description nobody offered.',
      suggestion: "State the second half on its own; drop the rejected one.",
      examples_bad: [
        "It isn't the tool. It's the habit.",
        "This wasn't a setback, it was a setup for the next release.",
        "The delay wasn't the network. It was the retry loop.",
        "Those aren't the metrics, they're the vanity numbers.",
        "This isn't failure. It's iteration.",
        "They're not customers; they are partners.",
        "These weren't accidents. They were choices."
      ],
      examples_ok: [
        # Predicate adjectives on both sides: a comment, not a replacement.
        "It isn't ready. It's close.",
        # Escalation word: that shape belongs to not-just-x-but-y.
        "It isn't only the cost. It is the delay too.",
        # The second clause needs a pronoun subject and a copula.
        "It wasn't the alarm that woke me. The dog did.",
        # The two clauses must be adjacent.
        "It isn't the heat. Everyone says so, and they have said so for years. It's the humidity.",
        # Prepositional complements are ordinary contrast.
        "The message was not to him; it was to the clerk.",
        # Pronoun complement.
        "It was not me who called; it was the neighbour.",
        # The guard holds after the article, which is matched atomically.
        "The fire was not out; it was the only light left.",
        # A paragraph break ends the frame.
        "The plan was not the problem.\n\nIt was the schedule."
      ],
      rationale: "The frame rejects a description nobody proposed, then supplies the true " \
                 "one, so the sentence sounds like a correction while correcting nobody. It " \
                 "is 'not A but B' with the conjunction dropped and the second half promoted " \
                 "to its own clause, which is the form models reach for most. Ordinary prose " \
                 "contrasts two things this way too, so the rule reports the shape, not a " \
                 "verdict."
    ),
    Rule.new(
      id: "x-not-y",
      category: "false-correction",
      severity: "warning",
      confidence: "medium",
      # The corrective turned round: the true half first, the rejected half
      # trailing after a comma ("That's a collection gap, not a clean bill.").
      # not-x-but-y and isnt-x-its-y only see the order where the rejection
      # comes first.
      #
      # Narrowed on structure. The subject is a deictic ("that's", "it was",
      # "this is") or one of the abstract head nouns bare-equative uses ("The
      # problem is scope, not speed."), so "The meeting is Tuesday, not
      # Wednesday." has the wrong subject. Neither half may open on a capital
      # or a digit, which keeps out dates, names and version numbers ("It's
      # Tuesday, not Wednesday."), nor on a preposition, a degree word or
      # "just"/"only", and the rejected half may not be a pronoun ("that's
      # your problem, not mine"). Each half is at most four words, and the
      # rejected half must end the clause, so a longer contrast that goes on
      # to explain itself is out.
      #
      # Medium confidence. Reference docs write the same shape to head off a
      # real misreading ("it is a line number, not a file name"), at about one
      # per million words, and so do people elsewhere. A flag reports the
      # shape, not a verdict.
      pattern: /\b(?:(?:that|it|this)['’]s|(?:that|it|this)(?:[ \t]|\r?\n(?!\s*\n))+(?:is|was)
                 |(?-i:[Tt])he(?:[ \t]|\r?\n(?!\s*\n))+
                  (?:tell|point|question|problem|issue|lesson|difference|trick|move|risk|goal|reason|pattern|insight|takeaway|shift|bet|catch|gap|bottleneck|failure|mistake|secret|magic|challenge|tension|trap)
                  (?:[ \t]|\r?\n(?!\s*\n))+(?:is|was))
                (?:[ \t]|\r?\n(?!\s*\n))+
                (?>(?:a|an|the)(?:[ \t]|\r?\n(?!\s*\n))+)?
                (?!(?:actually|just|only|merely|simply|even|because|that|to|in|on|at|for|from|with|by|as|so|yet|always|never|all|too|very|quite|really|necessarily|exactly|much|many|one|least|now|here|there|about|until|unlike|like|if|when|whether)\b)
                (?-i:[a-z])[\w'’-]*(?>(?:[ \t]+[a-z][\w'’-]*){0,3}),
                (?:[ \t]|\r?\n(?!\s*\n))+not(?:[ \t]|\r?\n(?!\s*\n))+
                (?>(?:a|an|the)(?:[ \t]|\r?\n(?!\s*\n))+)?
                (?!(?:actually|just|only|merely|simply|even|because|that|to|in|on|at|for|from|with|by|as|so|yet|always|never|all|too|very|quite|really|necessarily|exactly|much|many|one|least|now|here|there|about|until|unlike|like|if|when|whether
                   |mine|yours|his|hers|ours|theirs|me|you|him|her|us|them|it|this|those|these)\b)
                (?-i:[a-z])[\w'’-]*(?>(?:[ \t]+[a-z][\w'’-]*){0,3})
                (?=[ \t]*(?:[.;!?:]|[—–]|\z|\r?\n))/ix,
      message: '"X, not Y" corrects a description nobody offered.',
      suggestion: "State the first half on its own; drop the rejected one.",
      examples_bad: [
        "That's a collection gap, not a clean bill.",
        "It was a gap, not a failure.",
        "The problem is scope, not speed.",
        "That's the point, not the bug.",
        "This is a marathon, not a sprint.",
        "It was a judgment call, not a bug."
      ],
      examples_ok: [
        # Concrete contrasts with a non-deictic subject, or no copula.
        "The meeting is Tuesday, not Wednesday.",
        "Use the v2 endpoint, not v1.",
        # A capital or a digit is a date, a name or a value.
        "It's Tuesday, not Wednesday.",
        "That's 40 minutes, not 30.",
        # A pronoun in the rejected half is a plain contrast of people.
        "That's your problem, not mine.",
        # The rejected half must end the clause.
        "It was a gap, not a failure of the whole review process as it was designed.",
        # "not just" belongs to not-just-x-but-y.
        "It's a gap, not just a delay.",
        # "actually" belongs to actually-not-x.
        "Despite the name, it is actually a byte string, not text."
      ],
      rationale: "The frame rejects a description nobody proposed, so the sentence sounds " \
                 "like a correction while correcting nobody. It is 'not A but B' turned " \
                 "round, with the true half first and the rejection trailing. Reference " \
                 "writing uses the shape to head off a real misreading, so the rule reports " \
                 "the shape, not a verdict."
    ),
    Rule.new(
      id: "not-by-x-but-by-y",
      category: "false-correction",
      severity: "warning",
      confidence: "medium",
      # The corrective built on a repeated preposition: "not by A, but by B",
      # "not from A but from B". The copula rules above cannot see it because
      # nothing precedes "not" but the verb or a dash, so the anchor here is
      # the preposition itself, which must repeat after "but". That repetition
      # is the whole narrowing: a different preposition on the B side is a
      # concession or an afterthought, not a correction.
      #
      # A is capped at six words and B may not open with a pronoun. Neither
      # guard removes a false positive -- every corpus hit is the real shape
      # -- they only keep the match from running across a sentence.
      pattern: /\bnot(?:[ \t]|\r?\n(?!\s*\n))+
                 (?<prep>by|for|from|with|about|in|on|at|to|of|through|because(?:[ \t]|\r?\n(?!\s*\n))+of|out(?:[ \t]|\r?\n(?!\s*\n))+of)
                 (?:[ \t]|\r?\n(?!\s*\n))+
                 (?:[\w'’-]+(?:[ \t]|\r?\n(?!\s*\n))+){0,5}[\w'’-]+
                 ,?(?:[ \t]|\r?\n(?!\s*\n))+but(?:[ \t]|\r?\n(?!\s*\n))+
                 (?:rather(?:[ \t]|\r?\n(?!\s*\n))+)?
                 \k<prep>(?:[ \t]|\r?\n(?!\s*\n))+
                 (?!that\b|this\b|it\b|him\b|her\b|them\b|me\b|us\b|you\b|which\b|whom\b|what\b)
                 (?:a\s+|an\s+|the\s+)?[\w'’-]+/ix,
      message: '"not by A, but by B" is the corrective frame on a repeated preposition.',
      suggestion: "Say what it was by; drop the 'not by… but by' frame.",
      examples_bad: [
        "We won not by luck but by preparation.",
        "The gain came not from the model, but from the data.",
        "Judge it not on the demo but on the deployment.",
        "Revenue grew this quarter — not by a rounding error, but by a margin that survives any cut of the data."
      ],
      examples_ok: [
        # The preposition changes: a contrast, not a correction.
        "He came not for the money but with an apology.",
        # B-side pronoun.
        "She wrote not to him but to them.",
        # A capped at six words.
        "The deal closed not in the long slow grind of the seventh week, but in an afternoon.",
        # "not only" belongs to the escalation rules, and the B preposition here would not repeat anyway.
        "It was not only for the money.",
        # A paragraph break ends the frame.
        "We won not by luck\n\nBut by then it hardly mattered."
      ],
      rationale: "The 'not A but B' corrective with the copula swapped for a repeated " \
                 "preposition, which is how a model corrects a claim about means or cause " \
                 "('not by luck, but by design'). People write it too -- Thoreau and Melville " \
                 "both lean on it -- and the rule reports the shape; a human reader decides " \
                 "whether it earned its place."
    ),
    Rule.new(
      id: "rule-of-three",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # A comma before the first word, across any whitespace, means the tail
      # of a longer series; \K drops that prefix so the note points at the
      # first word, and the word-character guard keeps it from starting mid-word.
      pattern: /(?:\A|(?<=[^,\s]))\s*\K(?<![\w'-])[\w'-]+,\s+[\w'-]+,\s+(?:and\s+)?[\w'-]+[.!?]/,
      message: "Three single words in a comma series closing a sentence. Keep it if the " \
               "sentence names three real things; rewrite it if the third item is there for cadence.",
      suggestion: "Fine in moderation; watch for the AI habit of ending on triplets.",
      examples_bad: ["It was fast, cheap, and simple."],
      examples_ok: [
        "We met on Tuesday afternoon.",
        # Phrasal items do not match; the closing two slots take one word each.
        "It was very fast, very cheap, and very simple.",
        # Four or more items are a list, not a triad.
        "Pack tents, stoves, rope, lamps, and maps.",
        "We grow beans, leeks, chard, kale.",
        "Pack tents, fly-sheets, pegs, and rope.",
        "Load the van with crates,\n    ladders, buckets, and brooms."
      ],
      rationale: "Rule-of-three endings are a model habit, and people write real three-item lists " \
                 "too. The regex cannot tell them apart, so the note is a prompt for the reader to " \
                 "judge, not a verdict. The closing two items must be single words; a triad of phrases is three ordinary " \
                 "list items to a regex, so those are left unflagged rather than guessed at. The last " \
                 "three words of a longer series are not a triad and are left alone too."
    ),
    # clause-triad-then was cut. The pattern (comma-clause, comma-clause,
    # "then" clause) had no way to require the clauses actually be parallel
    # process steps -- against a 1M-word human corpus it went 0-for-40 on its
    # own description, catching ordinary conditionals ("when A, and B, then
    # C") and unrelated comma-separated fragments instead. A skip for leading
    # if/when/once didn't hold up either: real conditionals don't reliably
    # announce themselves at the match boundary ("but, when he does speak,
    # then...", elliptical legal "shall... then..."). It was also the most
    # expensive rule in the catalog at 65% of scan time on 1MB. Per
    # CLAUDE.md: some tells can't be regexes; this was one.
    Rule.new(
      id: "everyone-nobody",
      category: "cadence",
      severity: "warning",
      confidence: "high",
      # The comma-spliced antithesis on quantifier subjects: "Everyone wants
      # the dashboard, nobody maintains it." One clause opens on
      # everyone/everybody, the other on nobody/no one/none or "one N"
      # ("everyone may pitch, one editor decides"), joined by a bare comma, and
      # the second clause closes the sentence. The comma splice is the
      # evidence: with "and" or "but" it is an ordinary sentence, and with a
      # period it is two. The first subject must open a clause (one or two
      # spaces after a stop, as elsewhere in the catalog), the two subjects
      # must differ in polarity, so the anaphoric "nobody is on my side,
      # nobody takes part with me" is not a hinge, and each clause is at most
      # eighty characters with no newline, so a hinge never crosses a
      # paragraph break and the comma gap is at most two spaces.
      #
      # The "one N" and "none" subjects need guards, because the comma slot
      # also holds phrases that are not clauses. "one of them", "one by one",
      # "one per ticket", and a measure ("one hour before the talk") are out;
      # so is a capitalised "One" mid-sentence, a proper noun, which the
      # case-sensitive lookahead catches under /i. "none of which" is a
      # relative clause and "none louder than" a comparative, and both are
      # out.
      pattern: /(?:^|(?<=[.!?:;])[ \t]{1,2})\K
                (?:(?:everyone|everybody)[ \t]+[^,.;:!?\n]{2,80},[ \t]{1,2}
                     (?:nobody|no[ \t]+one|none(?![ \t]+(?:of|more|less|so)\b|[ \t]+\w+er\b)
                       |one[ \t]+(?!of\b|by\b|per\b|(?:hour|minute|second|day|week|month|year|dollar|cent|mile|foot|inch|pound|kilo|metre|meter)s?\b)(?-i:(?=[a-z]))[\w'’-]+)
                  |(?:nobody|no[ \t]+one)[ \t]+[^,.;:!?\n]{2,80},[ \t]{1,2}
                     (?:everyone|everybody|one[ \t]+(?!of\b|by\b|per\b|(?:hour|minute|second|day|week|month|year|dollar|cent|mile|foot|inch|pound|kilo|metre|meter)s?\b)(?-i:(?=[a-z]))[\w'’-]+))
                [ \t]+[^,.;:!?\n]{2,80}[.;!?]/ix,
      message: '"Everyone X, nobody Y." is the AI antithesis hinge.',
      suggestion: "Say which one is the problem, in its own sentence.",
      examples_bad: [
        "Everyone wants the dashboard, nobody maintains it.",
        "Run it like a newsroom desk: everyone may pitch, one editor decides.",
        "Nobody owns the file, everyone edits it.",
        "Everyone wanted the job, none applied.",
        # Two spaces after the stop still open a clause.
        "Ship it.  Everyone wants the dashboard, nobody maintains it.",
        # Clauses may run to eighty characters.
        "Everyone talks about observability in the abstract, nobody wants to own the pager rotation."
      ],
      examples_ok: [
        # A conjunction makes it a sentence, not a hinge.
        "Everyone left early, and nobody noticed.",
        # Pride and Prejudice (Austen, public domain): the same subject twice is
        # anaphora, not antithesis.
        "Nobody is on my side, nobody takes part with me;",
        # The second clause must close the sentence.
        "Everyone who came, nobody excepted, signed the book.",
        # A period is two sentences.
        "Everyone wants the dashboard. Nobody maintains it.",
        # "one of", "one by one", "one per", a measure, and a proper noun are
        # not a second subject.
        "Everyone signed up, one of them dropped out later.",
        "Nobody moved for a moment, one by one they stood up.",
        "Everybody got a ticket, one per person at the gate.",
        "Everyone arrived by noon, one hour before the talk.",
        "Nobody stirred in the hall, One Direction played on the radio.",
        # A relative clause and a comparative are not a second subject.
        "Everyone brought a dish, none of which we actually ate.",
        "Everyone in the room laughed, none louder than the author himself.",
        # A clause over eighty characters is a sentence of its own.
        "Everyone who has ever tried to keep a dashboard alive through two reorganisations and a migration knows the cost, nobody maintains it.",
        # A paragraph break is not a comma.
        "Everyone wants the dashboard,\n\nnobody maintains it."
      ],
      rationale: "The everyone/nobody hinge states a whole diagnosis as a balanced pair of " \
                 "clauses, and the balance is what makes it sound settled. Models reach for " \
                 "it to close a setup; careful writers join the clauses with a conjunction " \
                 "or give the problem its own sentence."
    ),
    Rule.new(
      id: "punch-sentence",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # The mid-paragraph punch: a verbless beat of one to three words wedged
      # between two long sentences. "...for the third time that quarter. Not
      # anymore. The new rota puts..." mic-drop-closer and
      # bare-auxiliary-closer take the long-then-short shape at the end of a
      # paragraph; this is the one in the middle, which the closer rules
      # refuse. The setup is the shared sixty-character prefix, and a
      # sentence of forty or more characters must follow on the same
      # paragraph, so a closer and a run of short sentences (short-run's
      # tell) are both left to their own rules.
      #
      # Read against RAID, the first draft fired on human prose at four
      # times its model rate, and every kind of hit is now a guard:
      #
      # A title or initial before the stop ("Mrs. Cadaver.", "John F.
      # Kennedy.", "St. Petersburg.") makes the proper name after it look
      # like a one-word sentence, so the stop the punch follows may not
      # close a capitalised word of one to four letters, or a lone lowercase
      # letter ("Swift v. Tyson"). The same guard on
      # the punch's own last word ("When Mr.", "Felix and Rev.") is why a
      # lone word must be five letters or more when capitalised; a lowercase
      # last word ("Not anymore.") is never an abbreviation.
      #
      # A short clause with a pronoun subject ("He agrees.", "She complies.",
      # "Both die.") is how a plot summary and a news brief move the story
      # along, and an imperative with a name or a noun subject ("Dawes
      # refuses.", "Set aside.") reads the same to a regex as a beat, so the
      # punch is two closed shapes: a negator (Not, No, Never, Nothing,
      # None) with up to two lowercase words after it, or one capitalised
      # word of five letters or more. A one-word imperative in procedural
      # prose ("Drain.", "Repeat.") still lands in the second shape, at about
      # one per 25,000 words of recipes, which the info severity allows for.
      pattern: /#{SENTENCE_OF_SIXTY_CHARACTERS_ENDING_IN_PUNCTUATION_AND_SPACE}\K
                (?<![A-Z]\.[ \t]|[A-Z][a-z]\.[ \t]|[A-Z][a-z]{2}\.[ \t]|[A-Z][a-z]{3}\.[ \t]|[ \t][a-z]\.[ \t]
                  |[A-Z]\.[ \t]{2}|[A-Z][a-z]\.[ \t]{2}|[A-Z][a-z]{2}\.[ \t]{2}|[A-Z][a-z]{3}\.[ \t]{2}|[ \t][a-z]\.[ \t]{2})
                (?:(?:Not|No|Never|Nothing|None)(?:(?:[ \t]|\r?\n(?!\s*\n)[ \t]*)[a-z][A-Za-z'’-]*){0,2}
                  |[A-Z][A-Za-z'’-]{4,})\.
                (?=[ \t]{1,2}[A-Z](?:[^.!?\n]|\r?\n(?!\s*\n)){40,})/x,
      message: "A verbless beat of three words or fewer between two long sentences is the AI punch.",
      suggestion: "Fold the beat into the sentence before or after it, or cut it.",
      examples_bad: [
        "The on-call engineer had been paged for the same cron job three nights running that week. Not anymore. The job now checks the lock file before it starts and exits quietly.",
        "The reviewers spent the whole afternoon arguing about whether the migration should run in one pass. Never again. The first half ran on Tuesday and the second half is still waiting on a sign-off.",
        "Every team we talked to had a wiki page describing the release process in loving detail. No exceptions. The page had not been touched since the person who wrote it left the company.",
        "The retry loop was supposed to give up after five attempts and page someone with the error. Simple. Instead it kept going all night because the counter reset on every restart."
      ],
      examples_ok: [
        # Paragraph-final: that is the closer rules' shape, not this one.
        "The reviewers spent the whole afternoon arguing about whether the migration should run in one pass. Not anymore.",
        # Followed by another short sentence: short-run's territory.
        "The reviewers spent the whole afternoon arguing about whether the migration should run in one pass. Not anymore. Nobody minded. The second half is still waiting on a sign-off from the platform team.",
        # A short clause with a pronoun subject is narrative, not a beat.
        "The reviewers spent the whole afternoon arguing about whether the migration should run in one pass. It didn't. The first half ran on Tuesday and the second half is still waiting on a sign-off.",
        "Every team we talked to had a wiki page describing the release process in loving detail. Nobody read it. The page had not been touched since the person who wrote it left the company.",
        # A title or initial with its complement on the far side of the stop.
        "The committee met for the last time on a wet Thursday in the back room of the library annex. Mr. Whitaker moved that the minutes be approved as read and the motion carried without a vote.",
        "The only survivor of the crash on the coast road that spring was the widow of the lighthouse keeper, Mrs. Cadaver. The inquest sat for two days in the town hall and returned no verdict at all.",
        "The freight line ran west from the river through three counties before it reached the yards. St. Louis was the end of the line for most of the crews and the start of it for the rest.",
        "The freight line ran west from the river through three counties before it reached the yards. Cyrus M. Jarrett owned the yards and every siding on the line from the river to the state line.",
        "The rule that a federal court sitting in diversity applies general common law was set out in Swift v. Tyson. The decision stood for nearly a century before the court overruled it in Erie.",
        # Digits are data, and a quotation mark is dialogue.
        "The freight line ran west from the river through three counties before it reached the yards. Fig. 2 shows the route as it stood in 1890 and the sidings that were added after the flood.",
        "The freight line ran west from the river through three counties before it reached the yards. \"Enough.\" The foreman waved the crew back toward the sheds and nobody argued with him.",
        # Four or more words is a sentence, not a beat.
        "The freight line ran west from the river through three counties before it reached the yards. The crews liked it. The foreman waved the crew back toward the sheds and nobody argued with him."
      ],
      rationale: "The beat withholds the verb and the object the long sentence set up and " \
                 "hands the reader a pause instead. People write one on purpose; a draft " \
                 "that keeps doing it is the tell, which is why it ships at info."
    ),
    Rule.new(
      id: "np-fragment-and",
      category: "cadence",
      severity: "warning",
      confidence: "medium",
      # A whole sentence that is two noun phrases and an "and": "A named owner
      # and a quarterly review." It is the fix half of a model's
      # problem-then-fix pair, with the verb left for the reader to supply.
      # The sentence must open on A/An/One at a sentence start or after a
      # list marker (the pair's usual habitat is a bulleted list), the second
      # phrase must open on a/an/one, each phrase is one to three words, and
      # nothing else may be in the sentence. No auxiliary or modal may appear
      # anywhere in it, contractions included, so "A man and a woman were
      # there." and "A man and a woman aren't here." never match.
      #
      # Medium confidence, and this is why: a lexical verb is invisible to the
      # pattern, so "A car and a truck collided." has the same shape and
      # flags. The corpora say that sentence is rare (one hit in 1.25M words
      # of public-domain prose, most of it narrative), but it is a complete
      # sentence, and nothing a regex can see separates it from the fragment.
      pattern: /(?:^|(?<=[.!?])[ \t]{1,2})(?:[-*+•][ \t]+|\d+[.)][ \t]+)?\K(?:A|An|One)(?:[ \t]|\r?\n(?!\s*\n))+
                (?:(?!(?:(?:is|are|was|were|be|been|being|am|has|have|had|having|does|do|did|can|could|will|would|shall|should|must|may|might|ought|ain)(?![\w'’-])|\w+n['’]t(?![\w'’-])))[\w'’-]+(?:[ \t]|\r?\n(?!\s*\n))+){0,2}(?!(?:(?:is|are|was|were|be|been|being|am|has|have|had|having|does|do|did|can|could|will|would|shall|should|must|may|might|ought|ain)(?![\w'’-])|\w+n['’]t(?![\w'’-])))[\w'’-]+,?(?:[ \t]|\r?\n(?!\s*\n))+and(?:[ \t]|\r?\n(?!\s*\n))+(?:a|an|one)(?:[ \t]|\r?\n(?!\s*\n))+
                (?:(?!(?:(?:is|are|was|were|be|been|being|am|has|have|had|having|does|do|did|can|could|will|would|shall|should|must|may|might|ought|ain)(?![\w'’-])|\w+n['’]t(?![\w'’-])))[\w'’-]+(?:(?:[ \t]|\r?\n(?!\s*\n))+|(?=\.))){1,3}\.(?=\s|\z)/x,
      message: '"A X and a Y." as a whole sentence is an AI fragment.',
      suggestion: "Give the sentence a verb, or fold it into the one before.",
      examples_bad: [
        "Nobody checked it after launch. A named owner and a quarterly review.",
        "One merger and a version-controlled folder.",
        "An owner and a deadline.",
        # The pair's usual habitat.
        "- A named owner and a quarterly review.",
        "1. A named owner and a quarterly review.",
        # A comma before "and" is still the pair.
        "A named owner, and a quarterly review."
      ],
      examples_ok: [
        "A man and a woman were waiting at the door.",
        "A dog and a cat can share a house.",
        # Contractions and the rarer auxiliaries are auxiliaries too.
        "A man and a woman aren't here.",
        "A boy and a girl shall meet.",
        "A boy and a girl ought to know.",
        # Not at a sentence start.
        "We hired a designer and an engineer.",
        # More than three words on a side is a clause, not a label.
        "A long walk down to the river and a swim before breakfast.",
        # Only "and" between two phrases; a list is not the pair.
        "A hammer, a saw, and a level."
      ],
      rationale: "Two noun phrases and an 'and', standing as a sentence, is how a model " \
                 "hands over a fix without committing to a verb: the reader supplies " \
                 "'you need' or 'add'. A short sentence with a plain verb ('A car and a " \
                 "truck collided.') has the same shape and cannot be told apart, which is " \
                 "why this is a question rather than a verdict; a draft full of them, " \
                 "especially as list items, should be read as a warning."
    ),
    Rule.new(
      id: "negative-subject",
      category: "cadence",
      severity: "warning",
      confidence: "medium",
      # A negative pronoun (Nothing, Nobody, No one, None) as the subject of
      # a clause, where the clause carries one of two structural markers
      # instead of stopping at the bare subject and verb. Bare "Nothing
      # happened." and "No one knows." are the common case in ordinary
      # prose and are not matched on their own; a regex cannot tell a
      # lexical verb from any other word, so the narrowing has to come from
      # what surrounds the subject, not from the verb.
      #
      # A third frame is "No" plus a common noun carrying the role ("No
      # vendor holds a contract."): capital "No" at a clause start (the
      # frame-1 set, conjunctions included), then a lowercase word other
      # than "one", with at least three more words before the sentence
      # ends. A shorter run is usually a verbless fragment or a sign ("No
      # answer.", "No milk either.", "No parking on Sundays."), not a
      # clause with a subject; the count is structure, not a word list. It
      # costs some fair hits ("No known failure modes."). It is held
      # case-sensitive with (?-i:...), so a lowercase "no" inside a clause
      # ("two real roots and no real numbers") is an object, not a
      # subject, and stays out. Read in
      # design documents, READMEs and reference documentation, most of its
      # hits were ones a reader would rewrite to name what is missing.
      #
      # One other frame was probed and cut: a bare pronoun with a
      # prepositional phrase before the verb ("Nobody on the on-call page
      # owns the service.") looked narrower, since the PP seemed to be
      # dressing up a vague subject. It isn't: "Nobody on the team has
      # reviewed the migration yet.", "Nothing in the runbook mentions this
      # failure mode." and "No one from the platform team joined the
      # postmortem." have the same shape and are exactly the opposite of
      # the tell -- a real, specific absence, with the PP naming the scope.
      # Nothing here can tell those apart from "Nobody on the on-call page
      # owns the service.", which has the identical shape, and there is no
      # structural narrowing left to try that does not become a word or
      # exception list, so it ships cut.
      #
      # A clause starts at the beginning of the text, at a full stop,
      # question mark, exclamation mark, semicolon or colon, or at a line
      # break -- actually-not-x's clause-start set. Frame 1 below adds one
      # more: after a coordinating conjunction (and, but, or, so, yet, nor),
      # since that is how a second clause opens inside one sentence
      # ("...and nothing is queued"). Frame 2 stays on the plain
      # clause-start set: a conjunction most often joins two noun phrases
      # inside one clause, not two clauses ("two real roots and no real
      # numbers"), and nothing here can tell the two apart, so only the
      # frame that already requires its own internal "and" reaches past it.
      #
      # The two frames, each pinned by its own examples_ok:
      #   1. Two negative-subject clauses joined by "and" -- the pronoun
      #      pairing repeats, which is the cadence itself ("Nothing is
      #      deployed and nothing is queued.").
      #   2. A negative-subject clause whose object carries its own negated
      #      relative clause ("nothing gets merged that does not get
      #      reviewed."). The relative clause's negation is the full closed
      #      set of auxiliaries and their contractions -- does/do/did,
      #      has/have/had, is/are/was/were -- not just does/do/did. What
      #      follows the negation runs one to ten words, atomic, not one to
      #      three: "that does not pass the full suite first" needs the
      #      room, and the boundary (a full stop or a clause break) is what
      #      keeps the run from drifting into the next clause, not the cap.
      #
      # A clause the rule flags does not have to be the last clause in the
      # sentence: what ends it is a full stop, or a clause break (a comma
      # before a coordinating conjunction, or a bare comma, semicolon or
      # colon), so "Nothing merges here, and nothing that fails review
      # merges elsewhere either." is caught by the first clause rather than
      # missed for want of a period at the end of the sentence. Each
      # frame's word count between the subject and that boundary is capped
      # and atomic, so an unpunctuated run cannot backtrack
      # catastrophically. Frame 1's first predicate excludes "and" as one
      # of its words, and frame 2's first predicate excludes "that": each
      # is followed by that literal word, and an atomic group cannot
      # backtrack to give it back once it has swallowed it as an ordinary
      # word instead.
      #
      # A clause start may also carry one or two markdown emphasis markers
      # (*, _) directly before the subject, since a markdown document bolds
      # or italicizes the opening of a sentence or a list item structurally
      # ("*Nothing is posted and nothing is vacant..."), the same way a
      # sentence start already tolerates a list marker elsewhere in this
      # file. The marker is inside the match, same as the subject.
      pattern: /(?:\A|(?<=[.;:!?\n])[ \t]*|\b(?:and|but|or|so|yet|nor)\b[ \t]+)\K(?:[*_]{1,2})?
                  (?:Nothing|Nobody|No[ \t]+one|None)(?>(?:[ \t]+(?!and\b)[\w'’-]+){1,8})[ \t]+and[ \t]+
                  (?:Nothing|Nobody|No[ \t]+one|None)(?>(?:[ \t]+[\w'’-]+){1,8})
                  (?:[.!?]|,[ \t]+(?:and|but|or|so|yet|nor)\b|[,;:])
                |
                (?:\A|(?<=[.;:!?\n])[ \t]*)\K(?:[*_]{1,2})?
                  (?:Nothing|Nobody|No[ \t]+one|None)(?>(?:[ \t]+(?!that\b)[\w'’-]+){1,3})[ \t]+that[ \t]+
                  (?:(?:does|do|did|has|have|had|is|are|was|were)[ \t]+not|(?:doesn|don|didn|hasn|haven|hadn|isn|aren|wasn|weren)['’]t)
                  (?>(?:[ \t]+[\w'’-]+){1,10})
                  (?:[.!?]|,[ \t]+(?:and|but|or|so|yet|nor)\b|[,;:])
                |
                (?:\A|(?<=[.;:!?\n])[ \t]*|\b(?:and|but|or|so|yet|nor)\b[ \t]+)\K(?:[*_]{1,2})?
                  (?-i:\bNo[ \t]+(?!one\b)[a-z][\w\/-]*)(?=(?:[ \t]+[^\s.!?]+){3})
                /ix,
      message: '"Nothing/Nobody/No one/No X" as the subject names no one and nothing specific.',
      suggestion: "Name the specific thing that is missing, or who is responsible for it.",
      examples_bad: [
        "Nothing is deployed and nothing is queued.",
        "The queue is empty; nothing gets merged that does not get reviewed.",
        # A clause break, not the end of the sentence, closes each frame.
        "Nobody merges anything that hasn't passed review.",
        "Nothing is staged and nothing is promoted this week, and the freeze holds through Friday.",
        # A longer relative-clause tail than three words.
        "One rule holds every release: nothing ships that does not pass the full suite first.",
        # A markdown emphasis marker opening the sentence.
        "*Nothing is queued and nothing is running on the batch cluster tonight.",
        # "No" plus a common noun as the subject.
        "No vendor holds a contract.",
        "The rollout went out on Tuesday. No regressions were reported by the canary."
      ],
      examples_ok: [
        # The bare pronoun and a plain verb, with neither of the two frames.
        "No one knows.",
        "Nothing happened.",
        "Nobody owns the service.",
        # A single clause, not a pairing: no second "and nothing ...".
        "Nothing is deployed.",
        # A conjunction clause start with a plain verb, no pairing.
        "But nobody replied.",
        # "and nothing" inside one clause, not a second full clause.
        "The team reviewed the proposal and nothing else mattered.",
        # "and" joining two noun phrases inside one clause ("has two real
        # roots and no real numbers"), not opening a second clause -- the
        # conjunction clause-start is frame 1's alone, and the "No" + noun
        # frame wants a capital "No", so a lowercase object stays quiet.
        "The equation has two real roots and no real numbers outside that range.",
        # "No" + noun needs a clause start: mid-clause it is an object.
        "Set the flag to No to skip the check.",
        # "No" as an answer, followed by a comma, and "No one" are not the frame.
        "No, the cache is not shared.",
        # A "No" + noun fragment or sign, under three more words before the
        # sentence ends.
        "No answer.",
        "There was no bread. No milk either.",
        "No parking on Sundays.",
        # The cut PP frame's shape: a real, specific absence, the
        # prepositional phrase naming the scope, not a vague subject
        # dressed up to look concrete. The maintainer's own examples.
        "Nobody on the team has reviewed the migration yet.",
        "Nothing in the runbook mentions this failure mode.",
        "No one from the platform team joined the postmortem."
      ],
      rationale: "A negative pronoun standing as the subject names nothing specific, and a " \
                 "'No' with a noun says what is absent without saying what is there instead. A " \
                 "sentence built to look concrete around it -- a paired clause, a negated " \
                 "relative clause -- reads as if it said something when the subject still " \
                 "names no one and nothing. Bare 'Nothing happened' is ordinary prose and is " \
                 "left alone; the tell is the extra structure dressing up a subject that was " \
                 "never named."
    ),
    Rule.new(
      id: "quip-question",
      category: "reader-address",
      severity: "info",
      confidence: "medium",
      # The verbless question that opens a pitch: "No invite?", "New to the
      # tool?", "Still stuck?", "Ready to start?". It must start a sentence,
      # open on one of a short list of words, run one to four more words, and
      # end on the question mark, with no auxiliary or contraction anywhere,
      # so a real question ("Not what you expected?" flags, "Is it new?" does
      # not) stays out. "Need" and "Want" are not on the list: "Need help?"
      # is a question with its verb elided, not a verbless one. Gaps may
      # cross a hard-wrapped newline but never a paragraph break. Ships at
      # info: dialogue and forum replies ask the same shape of a person, and
      # one is a question, not a verdict.
      pattern: /(?:^|(?<=[.!?])[ \t]{1,2})\K(?:No|New|Still|Not|Already|Ready|Curious|Unsure|Stuck|Tired|Confused|Worried)(?:[ \t]|\r?\n(?!\s*\n))+
                (?:(?!(?:is|are|was|were|has|have|had|do|does|did|can|could|will|would|should|must|may|might|am|[\w]+n['’]t)\b)[\w'’-]+(?:[ \t]|\r?\n(?!\s*\n))+){0,3}(?!(?:is|are|was|were|has|have|had|do|does|did|can|could|will|would|should|must|may|might|am|[\w]+n['’]t)\b)[\w'’-]+[ \t]*\?/x,
      message: "A verbless opening question is a marketing-copy tell.",
      suggestion: "Ask it as a sentence, or state what follows without the setup.",
      examples_bad: [
        "No invite? Start a team of your own.",
        "New to the tool? Read the guide first.",
        "Still stuck after that? Ask in the channel.",
        "Ready to start?",
        "Not what you expected?",
        # A hard-wrapped quip survives one newline.
        "Still\nstuck? Ask in the channel."
      ],
      examples_ok: [
        "Is it new?",
        "No, they aren't?",
        "Not sure if it will work?",
        # Not at a sentence start.
        "She asked, Still unsure?",
        # An elided verb is a question, not a quip.
        "Need help?",
        "Want the short version?",
        # Too long to be a quip.
        "Still waiting for the last batch of reviews from the other team?",
        # A paragraph break ends it, and the question mark stays on the line.
        "Not sure\n\nwhat happened here?",
        "Not sure what happened\n?"
      ],
      rationale: "A one-line question with no verb is the hook of a landing page, and a " \
                 "model reaches for it to open any section. People ask the same shape in " \
                 "replies, of a product or a person, so one flag is a question; several " \
                 "in a draft should be read as a warning."
    ),
    Rule.new(
      id: "mic-drop-closer",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # The kicker: a sentence of at least sixty characters, then a closer of
      # two to eight words that ends the paragraph and opens on a quantifier
      # ("Nothing here needs a new login.", "Most teams end up
      # with two.", "Then find out whether it paid off."). The long sentence
      # must start a sentence itself, so the scan is linear, and \K drops it
      # from the match so the note points at the closer. The closer must be
      # the last thing in the paragraph: a blank line or the end of the text
      # must follow, so the same sentence mid-paragraph, or a bullet followed
      # by another bullet, is just a sentence. Both sentences may cross a
      # hard-wrapped newline. Whitespace inside the long sentence is capped at
      # two spaces a run, so a URL or code span blanked before the scan cannot
      # manufacture the sixty characters. The gap between the two sentences
      # is one or two spaces, and the closer needs at least two words.
      #
      # "That", "This" and "It" were in the opener list and are out. They are
      # not quantifiers, and procedural writing ends a step with one as a
      # matter of course: every hit in 2.25M words of engineering prose was a
      # bare demonstrative closing a paragraph after a long sentence -- "This
      # completes the roughing operations.", "This is the normal running
      # position." The quantifiers carry the tell; the demonstratives are
      # ordinary, and no examples_bad used one.
      #
      # Medium confidence, and the rationale says why: people end paragraphs this
      # way too, at about 150 per million words on Hacker News. One is
      # nothing. A draft where most paragraphs end this way is the tell, and
      # an agent that sees the flag repeat should read the family as a
      # warning.
      # The long-sentence prefix is wrapped in an atomic group. Its branches
      # cannot match [.!?], so the greedy run always ends at the first
      # sentence-ending punctuation or paragraph break and no shorter partition
      # can ever satisfy the [.!?] that follows -- backtracking into it only
      # ever fails. Without (?>...) it fails slowly: PDF-extracted prose with
      # long unpunctuated stretches (the Columbia report has an 864-character
      # one) sent this into catastrophic backtracking, 62 seconds for a 2 KB
      # window and no completion on the 1.1 MB document.
      pattern: /#{SENTENCE_OF_SIXTY_CHARACTERS_ENDING_IN_PUNCTUATION_AND_SPACE}\K
                (?:Nothing|Most|None|Everything|Everyone|Nobody|Then|Neither|Both)
                (?:,?(?:[ \t]|\r?\n(?!\s*\n))+[\w'’-]+){1,7}[.!?](?=[ \t]*(?:\r?\n[ \t]*(?:\r?\n|\z)|\z))/x,
      message: "A short quantifier-led closer after a long sentence is the AI kicker.",
      suggestion: "Cut the closer, or move the claim to the front of the paragraph.",
      examples_bad: [
        "Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works. Nothing here needs a new login.",
        "Keep a private notebook for the drafts where taste matters, and a shared one for the work that passes between desks. Most teams end up with two.",
        "Ship the shared notebook to a team that has agreed on the owner, the folder, and the first task it will hold. Then find out whether it paid off.\n\nNext week: the audit.",
        # Both sentences may be hard-wrapped.
        "Each step can be done in the app, pasted into whichever\nassistant the company allows, or run the way the team\nalready works. Nothing here\nneeds a new login.\n"
      ],
      examples_ok: [
        # No long sentence before it.
        "Nothing here needs a new login.",
        # Not the end of the paragraph, wrapped or not.
        "Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works. Nothing here needs a new login. The prompts are in the appendix.",
        "Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works. Nothing here needs a new login.\nThe prompts are in the appendix.",
        # A closer that does not open on the list.
        "Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works. We kept the prompts short.",
        # Too long to be a kicker.
        "Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works. Most of the teams we spoke to ended up using a mix of two of them.",
        # Too short to be a kicker.
        "Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works. Nothing.",
        # More than two spaces is not a sentence gap.
        "Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works.   Nothing here needs a new login.",
        # A bullet followed by another bullet is not a paragraph end.
        "- Each step can be done in the app, pasted into whichever assistant the company allows, or run the way the team already works. Nothing here breaks.\n- We moved the deploy script into the repo so the on-call rota could run it. Nothing here breaks.\n- The rest is in the appendix and needs no change from anyone on the team.\n",
        # Blanked text cannot make the long sentence.
        "See                                                                          here. Nothing here breaks.\n",
        # A bare demonstrative closing a step is how procedural writing ends
        # a paragraph. Wording follows Turning and Boring (1919) and
        # Aviation Engines (1917), both public domain by date.
        "The cutting tools are set to the dimensions required for the finished work, and the stops are locked. This completes the roughing operations.",
        "The magneto is protected from oil and grit by a cover that is easy to remove for service. This means prolonged life for the magneto."
      ],
      rationale: "A short sentence after a long one borrows emphasis from the contrast, " \
                 "and a model spends that emphasis at the end of nearly every paragraph, " \
                 "restating the point it has just made. People write the shape too, at " \
                 "about 150 per million words, so one flag means nothing; a draft " \
                 "where the flag repeats paragraph after paragraph should be read as a " \
                 "warning, and the fix is usually to delete the closer outright."
    ),
    Rule.new(
      id: "bare-auxiliary-closer",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # The same long-sentence-then-short-closer shape as mic-drop-closer,
      # but the tell lives in the verb, not the subject. mic-drop-closer's
      # closer opens on a quantifier and keeps a full verb with its object
      # ("Nothing here needs a new login."). This one carries no verb at
      # all: the closer's verb phrase has been elided down to the bare
      # auxiliary that would have introduced it, and the object it
      # promised never arrives -- "They found an exposed dashboard and
      # asked the agent running on it to hand over its own key. The agent
      # did." Because the tell is the missing verb, this rule needs no
      # subject list the way mic-drop-closer does, and "That", "This" and
      # "It" are not excluded here the way they are there: "This completes
      # the roughing operations." ends on a full verb with an object and
      # never matches (there is no auxiliary at the sentence's end), while
      # "This did." would, on the same subject mic-drop-closer had to bar.
      #
      # The closer is a one-to-three word subject running straight into the
      # bare auxiliary and a period, and, same as mic-drop-closer, it must
      # be the last thing in the paragraph -- a blank line or the end of
      # the text follows it. A closing quotation mark after the period is
      # not blank, so quoted dialogue never satisfies this and is excluded
      # the same way short-run excludes it. A negative lookahead drops any
      # closer that still holds "what", "that", "which", "who", "why" or
      # "how", because those mark a subordinate clause supplying its own
      # complement rather than an elided one: "Nobody knew who did." asks
      # "who did it", which the subject cap alone does not catch, since
      # "Nobody knew who" is itself only three words.
      #
      # Reuses mic-drop-closer's long-sentence prefix rather than pasting a
      # second copy of it; see that constant's comment for the atomic group
      # that keeps the scan linear.
      #
      # The negated form is bolted on with "n't" for every auxiliary except
      # two irregular ones: "can" already ends in n, so its negation is
      # "can't", not "cann't", and "will" negates to the different stem
      # "won't" rather than "willn't". Both are spelled out rather than
      # built by suffix, so the two most common contractions in the list
      # are not silently unmatchable.
      pattern: /#{SENTENCE_OF_SIXTY_CHARACTERS_ENDING_IN_PUNCTUATION_AND_SPACE}\K
                (?![^.!?\n]*\b(?:what|that|which|who|why|how)\b)
                [A-Z][\w'’-]*(?:[ \t]+[\w'’-]+){0,2}[ \t]+
                (?:(?:did|does|do|was|were|is|are|had|has|could|would|should|might|must)(?:n['’]t)?
                   |can(?:['’]t)?|will|won['’]t)\.
                (?=[ \t]*(?:\r?\n[ \t]*(?:\r?\n|\z)|\z))/x,
      message: "A closer that ends on a bare auxiliary is the AI verb-phrase-ellipsis kicker.",
      suggestion: "Cut the closer, or say what actually happened.",
      examples_bad: [
        "They found an exposed dashboard and asked the agent running on it to hand over its own key. The agent did.",
        "The team spent three weeks arguing about whether the migration was worth the downtime it would cost the on-call rotation. It wasn't.",
        "The reviewer asked whether a contractor with read access to the shared drive could still open the finance folder after the offboarding ran. She could.",
        "He asked whether the on-call engineer had actually paged the second responder before escalating past the fifteen-minute window. She had.",
        # The two irregular negated forms, pinned so a later rewrite of the
        # suffix can't quietly drop them again.
        "They double-checked whether the fallback path could still serve read traffic once the primary region failed over during the drill. It can't.",
        "The team hoped the migration window would close before the seasonal freight peak began overwhelming the warehouse systems. It won't."
      ],
      examples_ok: [
        # Not the end of the paragraph.
        "They found an exposed dashboard and asked the agent running on it to hand over its own key. The agent did. We logged the incident and rotated the key within the hour.",
        # A subordinate clause, not an elided one -- caught by the wh-word guard.
        "The team spent three weeks arguing about whether the migration was worth the downtime it would cost the on-call rotation. That is what it did.",
        # No long sentence in front of it.
        "The agent did.",
        # A subject longer than three words -- the cap, not the wh-guard, excludes it.
        "The engineer who had been paged in the middle of the night finally agreed with what the on-call reviewer had been saying for the better part of an hour about the rollback plan. The whole team already did.",
        # A full verb with an object, not a bare auxiliary.
        "Each step already passed local review before it reached the pipeline that runs on every push to the shared branch. It worked.",
        # A bare demonstrative closing a step is how procedural writing ends
        # a paragraph, and it ends on a full verb, not an auxiliary. Wording
        # follows Turning and Boring (1919) and Aviation Engines (1917),
        # both public domain by date; mic-drop-closer carries the same two
        # examples for the same reason.
        "The cutting tools are set to the dimensions required for the finished work, and the stops are locked. This completes the roughing operations.",
        "The magneto is protected from oil and grit by a cover that is easy to remove for service. This means prolonged life for the magneto."
      ],
      rationale: "The closer withholds exactly the thing the long setup built toward -- the " \
                 "verb and its object are gone, and only the bare confirmation that something " \
                 "happened is left standing. Plenty of ordinary writing drops the verb the " \
                 "same way when it confirms an expectation, and one flag proves nothing; a " \
                 "draft where it repeats is the tell."
    ),
    Rule.new(
      id: "short-run",
      category: "cadence",
      severity: "info",
      confidence: "medium",
      # Three consecutive sentences of thirty characters or fewer, each
      # opening on a letter and closing on a full stop, with no quotation
      # mark or digit in any of them: "Nobody used it. A named owner. Then a
      # review." The run must start at a real boundary (the text, a blank
      # line, a line ending on a stop, or a stop and one or two spaces), so
      # the short tail of a hard-wrapped long sentence never opens one; it
      # may cross a hard-wrapped newline but not a paragraph break, and the
      # indent after a newline is at most four spaces, so a URL or code span
      # blanked before the scan cannot weld two sentences. A list marker may
      # open the run, but consecutive bullets are a list, not staccato.
      #
      # Dialogue is excluded by the boundary: a closing quote after the stop
      # is not a space. A quotation mark inside a sentence is excluded by the
      # class. A sentence with a digit in it is data, and a run holding a
      # multi-letter abbreviation ("Prof.", "Dept.") is dropped, since the
      # abbreviation is not a sentence end.
      #
      # Three narrowings after 2.25M words of technical prose, all of them the
      # same mistake: reading document furniture as sentences.
      #
      # A "sentence" ending on a lone letter is a list label, not a sentence.
      # The guard used to cover capitals only, for initials ("Alan W."), so
      # lettered enumeration walked through it -- "Acronym e. OpNom f. Hazard
      # System record number g." is one form field, read as three sentences.
      # No English sentence ends on a bare letter, either case, so the guard
      # now covers both.
      #
      # Every sentence in the run must hold a space. A one-word "sentence" is
      # an abbreviation, and a citation line is nothing else: "Natl. Inst.
      # Stand. Technol." was a clean three-sentence run under the old shape.
      #
      # Every sentence opens on a capital. Lowercase-initial runs are speech
      # transcribed, not prose written: a cockpit voice recorder transcript
      # ("we all get gas. we go to divert to Albany. we pick up a load.") has
      # the staccato shape exactly, and an accident report carries pages of
      # it. A sentence in edited prose starts with a capital.
      #
      # And the run may not step over a list marker -- see MARKER below. Questions and exclamations are
      # left out because a run of them is a different device.
      #
      # Ships at info. A staccato run is a device people use on purpose, at
      # about thirty per million words on Hacker News, so one flag is a
      # question. A draft that keeps doing it is the tell, and an agent that
      # sees the flag repeat should read the family as a warning.
      # MARKER is the list furniture this rule has to see in order to ignore
      # it: a bullet glyph, the literal "o" that plain-text technical
      # documents use as one, a numbered item, and a lettered item. It opens a
      # run (a bullet may hold staccato) but may never sit *inside* one --
      # three bullets in a row are a list, which is what the comment above
      # always intended and the pattern did not enforce.
      pattern: /(?:\A|(?<=\n\n)|(?<=[.!?])[ \t]{0,2}\r?\n|(?<=[.!?])[ \t]{1,2})[ \t]{0,4}
                (?:[-*+•][ \t]+|o[ \t]+(?=[A-Z])|\d+[.)][ \t]+|[A-Za-z][.)][ \t]+(?=[A-Z]))?\K
                (?:[A-Za-z][^.!?\n"“”0-9]{3,29}(?<![^A-Za-z'’][A-Za-z])\.
                   (?:[ \t]{1,2}|\r?\n(?!\s*\n)[ \t]{0,4})
                   (?![-*+•][ \t]|o[ \t]+[A-Z]|\d+[.)][ \t]|[A-Za-z][.)][ \t]+[A-Z])){2}
                [A-Za-z][^.!?\n"“”0-9]{3,29}(?<![^A-Za-z'’][A-Za-z])\.(?=\s|\z)/x,
      message: "A run of three short sentences reads as AI staccato.",
      suggestion: "Join two of them, or give one of them a subordinate clause.",
      # Two whole-run exclusions, because each is a property of the run and
      # not of any one sentence in it. Three single-word "sentences" in a row
      # is a citation line ("Natl. Inst. Stand. Technol."), never staccato --
      # one single-word sentence is the archetypal kicker and stays. Three
      # lowercase-led sentences in a row is transcribed speech ("we all get
      # gas. we go to divert to Albany."); a run that reaches a capital
      # anywhere is prose, so identifier-initial writing ("npm was slow. git
      # blame helped. We moved on.") is untouched.
      skip: [
        /\b(?:Corp|Prof|Dept|Sept|Univ|Assn|approx|misc|cont|Ave|Blvd|Fig|Est|Inc|Ltd|vol|etc|Mrs|Mr|Ms|Dr|St|Jr|Sr|No)\./,
        /\A\S+\.[ \t\r\n]+\S+\.[ \t\r\n]+\S+\.\z/,
        /\A[a-z][^.!?]*\.\s+[a-z][^.!?]*\.\s+[a-z][^.!?]*\.\z/
      ],
      examples_bad: [
        "Nobody used it. A named owner. Then a review.",
        "The draft sat on one desk. Nobody else saw it. So it never shipped.",
        "Drafts only at first. Widen after a month. Two people sign off.",
        # A hard-wrapped run survives one newline.
        "Nobody used it. A named owner.\nThen a review.",
        # A bullet may hold a run.
        "- Nobody used it. A named owner. Then a review.",
        # An acronym ends a sentence; only a lone initial does not.
        "Nobody used it. We shipped it to QA. Then a review.",
        # A one-word sentence is the kicker, not an abbreviation, so only a
        # run made entirely of them is excluded.
        "The fix landed. Agreed. We moved on.",
        # A sentence may end on a possessive; that is not a bare letter.
        "We shipped a fix. The bug was Ana's. Nobody cared.",
        # Identifier-initial prose is the register this tool is aimed at, so a
        # run only counts as transcript when nothing in it reaches a capital.
        "git blame helped. npm was slow. We moved on."
      ],
      examples_ok: [
        "Nobody used it. A named owner and a quarterly review that the whole team can see.",
        # Dialogue.
        "\"Go now.\" \"I will.\" \"Then go.\"",
        # A quotation mark inside a sentence.
        "He said \"go\" today. Then a review. So it ended.",
        # A paragraph break ends the run.
        "Nobody used it. A named owner.\n\nThen a review.",
        # Questions and exclamations are a different device.
        "Who owns it? Nobody. Who checks it? Nobody.",
        # Two short sentences are a pair.
        "Ship it. Then find out if it was worth the effort and the wait.",
        # One sentence over thirty characters breaks the run.
        "Nobody used it. A named owner reviewed the draft again. Then a review.",
        # Numbers are data, and an initial is not a sentence end.
        "Hold cash. Expected value: 1000. Expected tax: none.",
        "Alan W. Prosser loves officer Kane. Nobody else does.",
        # An abbreviation is not a sentence end.
        "She wrote to Prof. Ellis at the Dept. Nobody replied to her.",
        # The tail of a hard-wrapped long sentence does not open a run.
        "The build had been red since Tuesday and nobody could say quite why, so we\nbisected it. Then we found the flake. It was a clock skew.",
        # Blanked text after a newline cannot weld two sentences.
        "Nobody used it. A named owner.\n                                  Then a review.",
        # Consecutive bullets are a list.
        "- Fast setup.\n- No config.\n- Free tier.\n",
        # Document furniture, not staccato. Wording follows a NASA hazard
        # report form, a NIST publication citation line and a NIST control
        # enumeration -- US government works.
        "Acronym e. OpNom f. Hazard System record number g.",
        "Phone q. Fax r. e-mail s.",
        "Natl. Inst. Stand. Technol.",
        "What type of event occurred; b. When the event occurred; c. Where the event occurred; d.",
        "o Shop was not a clean area. o Lighting was not adequate. o Space was limited.",
        # Consecutive bullets are a list, whatever each one says.
        "- Nobody used it here.\n- A named owner was set.\n- Then a review happened.",
        # Transcribed speech has the staccato shape and is not prose.
        # Wording follows an NTSB cockpit voice recorder transcript.
        "we all get gas. we go to divert to Albany. we pick up a load."
      ],
      rationale: "Short sentences in a row borrow force from their rhythm, and a model " \
                 "falls into the rhythm whenever it wants to sound decisive. People do it " \
                 "on purpose, about thirty times per million words, so one flag is a " \
                 "question; a draft where the flag repeats should be read as a warning."
    ),
    Rule.new(
      id: "em-dash",
      category: "punctuation",
      severity: "info",
      confidence: "medium",
      pattern: /—/,
      message: "Em dash — an AI punctuation tell.",
      suggestion: "Recast with a comma, parentheses, or a separate sentence.",
      examples_bad: [
        "It was — surprisingly — the best option.",
        "The fix is simple — do less."
      ],
      examples_ok: [
        # Hyphen in a compound modifier -- not the U+2014 this rule targets.
        "The state-of-the-art model shipped on time.",
        # En dash (U+2013) in a range: a different character entirely.
        "See pages 12–18 for the full account."
      ],
      rationale: "Models reach for the em dash by default; humans use it too, but far less " \
                 "often."
    ),
    Rule.new(
      id: "em-dash-overuse",
      category: "punctuation",
      severity: "warning",
      confidence: "high",
      pattern: /—(?:[^\n]|\n(?!\s*\n))*—(?:[^\n]|\n(?!\s*\n))*—/,
      message: "Three or more em dashes in one paragraph — an AI punctuation tell.",
      suggestion: "Recast with commas, parentheses, or separate sentences.",
      examples_bad: [
        "It was — I think — the best — no, the only — option.",
        # Hard-wrapped Markdown: the same paragraph, split across lines. The
        # tell is per-paragraph, not per-line, so this must still flag.
        "It was — I think — the best decision\nwe made all year — though nobody\nbelieved it at the time."
      ],
      examples_ok: [
        "It was — I think — a fine option.",
        # Two separate paragraphs, two dashes each -- never three within one
        # paragraph, even though the raw text has four dashes total.
        "It was — I think — a fine choice.\n\nAnother option — entirely separate — came up too."
      ],
      rationale: "Three or more em dashes packed into one paragraph is a denser interjection " \
                 "habit than most human writing settles into."
    ),

    Rule.new(
      id: "question-isnt",
      category: "false-correction",
      severity: "warning",
      confidence: "medium",
      # The resolving clause is required, so a plain rhetorical question never
      # matches. "The real question is" is ordinary English and is excluded by
      # the adjacency of "question" to the negated copula.
      pattern: /\bthe\s+question\s+is(?:n['’]?t|\s+not)\s+
                (?:whether|if|how|what|why|who)\b
                [^.!?\n]{0,80}?,\s*(?:it['’]?s|but)\b/ix,
      message: "The question isn't X, it's Y -- a correction of a question nobody asked.",
      suggestion: "Ask the question you mean to ask, and drop the discarded one.",
      examples_bad: [
        "The question isn't whether the model works, it's whether anyone trusts it.",
        "The question is not how fast it runs, but how often it fails.",
        "The question isn't what we build, it's who we build it for."
      ],
      examples_ok: [
        "The real question is whether the funding arrives.",
        "The question is whether the court will hear the appeal.",
        "The question isn't settled."
      ],
      rationale: "This is the corrective frame in interrogative dress: a question is raised " \
                 "only to be swapped for a better one, so the writer scores a point against " \
                 "nobody. The discarded question is usually the reasonable one, and stating " \
                 "the second question alone loses nothing."
    ),
    Rule.new(
      id: "less-about-more-about",
      category: "false-correction",
      severity: "warning",
      confidence: "medium",
      # The full frame is required at both ends. Bare "less about" and bare
      # "more about" are ordinary English on their own, and the subject slot
      # is limited to the pronouns so that a sentence with a real subject --
      # "the dispute is less about money" -- stays clean.
      pattern: /\b(?:it['’]?s|it\s+is|this\s+is|that['’]?s|that\s+is)\s+less\s+about\s+
                [^.!?\n]{1,60}?\b(?:(?:and\s+|,\s*)?more\s+about|than\s+about)\b/ix,
      message: "Less about X, more about Y -- a reframe that discards a reading nobody offered.",
      suggestion: "Say what it is about. The discarded half is usually filler.",
      examples_bad: [
        "It's less about the tooling and more about the habit.",
        "This is less about speed, more about consistency.",
        "That's less about money than about trust."
      ],
      examples_ok: [
        "It's less about the tooling than I expected.",
        "Tell me more about the delay.",
        "We care less about speed these days."
      ],
      rationale: "The reframe pairs a rejected description with an accepted one, so the " \
                 "sentence sounds like a correction while correcting nobody. The rejected " \
                 "half is chosen for the contrast, not because a reader proposed it, and " \
                 "the second half stands on its own."
    ),
    Rule.new(
      id: "trailing-significance-participle",
      category: "puffery",
      severity: "error",
      confidence: "high",
      # The verb list is closed. "underscoring" is left out because
      # underscores-highlights already flags it bare. Ten verbs that also
      # carry a person or a plain cause as the subject in ordinary prose
      # (driving, representing, reflecting, marking, contributing,
      # illustrating, demonstrating, emphasizing, echoing, affirming) were
      # out because people write them too; read in the engineering register,
      # most of their hits were ones a reader would rewrite, so they are in.
      # A regex cannot see the animacy of the subject ("recounted Bitski,
      # emphasizing certain words"), so a person as the subject still trips
      # them.
      #
      # "ensuring" is also out, despite scoring 1 hit in each corpus: neither
      # corpus contains software documentation, where "the mutex is held,
      # ensuring no two writers collide" states a real consequence rather than
      # claiming significance.
      #
      # Two guards keep gerund lists out. A preceding -ing word means the match
      # is the second item of a list ("cutting, shaping stone"), and a
      # following comma, "and", or "or" means it is not the last ("cutting,
      # shaping and sanding"). "signaling to" is the physical gesture.
      pattern: /\w+(?<!ing),[ \t]+
                (?:further[ \t]+|thereby[ \t]+|thus[ \t]+|ultimately[ \t]+)?
                (?:highlighting|showcasing|reinforcing|shaping|enhancing|
                   cementing|solidifying|embodying|fostering|facilitating|
                   signall?ing(?![ \t]+to\b)|driving|representing|reflecting|
                   marking|contributing|illustrating|demonstrating|
                   emphasi[sz]ing|echoing|affirming)
                (?![ \t]*(?:,|and\b|or\b))
                [ \t]+\S/ix,
      message: "Trailing -ing clause claiming significance -- a stock AI move.",
      suggestion: "Cut the clause, or state the consequence as its own sentence with a subject.",
      examples_bad: [
        "The bridge reopened in March, cementing its place in the city's skyline.",
        "Attendance doubled that year, highlighting the appeal of the new format.",
        "Its sign carries both languages, showcasing the range of visitors it draws.",
        "Trade routes crossed here for centuries, shaping the food people cook.",
        "The grant was renewed, further solidifying the lab's standing.",
        "The team shipped every week, reinforcing the sense that momentum mattered.",
        "The colour was mixed by hand, embodying the care the shop is known for.",
        "The lab was refitted last year, enhancing what the group can measure.",
        "The station sits beside the port, facilitating the movement of goods inland.",
        "The release landed on a Friday, marking a turning point for the project.",
        "Each field holds one plain value, representing the shape of the whole record.",
        "Sign-ups rose all year, reflecting the strength of the community.",
        "The cache was rebuilt, contributing to the stability of the service.",
        "The pilot ran for a month, demonstrating the value of the approach.",
        "The format stayed the same, echoing the spirit of the original design."
      ],
      examples_ok: [
        # The verb in its ordinary position, with a person or document as subject.
        "The report highlights the two findings that changed our minds.",
        "She emphasises the method rather than the results.",
        # Gerund lists: the match is a middle item, not a trailing clause.
        "The work involves cutting, shaping and polishing the stone.",
        "They spent the morning cutting, shaping stone for the wall.",
        "The class covers drawing, shaping, then firing the clay.",
        # The physical gesture, not a claim about meaning.
        "He turned toward the bar, signaling to the waiter.",
        # A paragraph break is not a comma.
        "The kiln runs hot\n\nShaping the clay comes first."
      ],
      rationale: "A participle hung off the end of a sentence, with a fact or an event as " \
                 "its subject, asserts what something means without anyone having to say it. " \
                 "An event cannot highlight or showcase anything; the claim belongs to a " \
                 "narrator who never appears. Careful writers put the verb in its own clause " \
                 "with a subject, or leave the significance to the reader."
    ),
    Rule.new(
      id: "trailing-restatement",
      category: "closer",
      severity: "info",
      confidence: "medium",
      # The restating tail: "…, which means working through the process
      # rather than around it". A regex sees the connective and not whether
      # the tail says the head again, and the sentence that prompted the rule
      # shares no content words between the two, so no overlap test reaches
      # it either. It runs by default by the maintainer's decision, not the
      # fair-hit gate, as a prompt: the reader judges each tail.
      #
      # Three connectives, and four participle frames that make the same
      # move. Nothing before the comma is inspected: a gloss ("_ma_, which
      # means hand") and a real tell after a code span or a bold phrase end
      # on the same characters, so a guard there costs more hits than it
      # saves. Glosses are a known cost of the rule. The participle
      # "meaning" must open on one of a closed set of determiners and
      # pronouns, which keeps out the noun ("meaning of"), the intention
      # ("meaning to come back") and the bare-noun gloss ("meaning six"); a
      # gloss that takes an article ("meaning the red stick") gets through.
      # Each participle frame needs a pronoun object and a closing word,
      # because the bare participle is ordinary English ("she left, leaving
      # the door open"). The closer on "making" is a comparative or
      # (im)possible and must end the clause or lead into "to", "for" or
      # "than", since "-er" alone is also "wonder", "offer" and "her". These
      # verbs stay off trailing-significance-participle, whose list is closed
      # to verbs an event can be the subject of.
      pattern: /,#{WRAP_GAP}+
                (?:which#{WRAP_GAP}+means\b
                  |which#{WRAP_GAP}+is#{WRAP_GAP}+to#{WRAP_GAP}+say\b
                  |meaning#{WRAP_GAP}+(?:that|the|a|an|this|these|those|it|he|she|we|you|they|there|nothing|every|each|any|all|most|some|your|our|their|its)\b
                  |making#{WRAP_GAP}+(?:it|them|us|you|the(?:#{WRAP_GAP}+[\w'’-]+){1,2})#{WRAP_GAP}+
                     (?:[a-z]+er|(?:im)?possible|(?:more|less)(?:#{WRAP_GAP}+[a-z]+)?)
                     (?=#{WRAP_GAP}+(?:to|for|than)\b|[ \t]*[.,;:!?)]|[ \t]*\r?\n|[ \t]*\z)
                  |allowing#{WRAP_GAP}+(?:it|them|us|you)#{WRAP_GAP}+to\b
                  |giving#{WRAP_GAP}+(?:them|us|you)#{WRAP_GAP}+(?:more|less|time|room)\b
                  |leaving#{WRAP_GAP}+(?:them|us|you)#{WRAP_GAP}+with(?:out)?\b)/ix,
      message: "A tail that may only say the sentence again. Cut it if it restates the first " \
               "part or states the obvious; keep it if it gives a consequence, a cost, a number " \
               "or a definition.",
      suggestion: "If the tail stays, consider giving it its own sentence with a subject.",
      examples_bad: [
        "We moved the checks into the build step, which means the errors show up before anyone opens a review.",
        "The new queue drains in order, which is to say nothing jumps ahead of an older job.",
        "Every job now records its own start time, meaning the log tells you when the run began.",
        "He signed at once, meaning he had read it already.",
        "We rebuilt the parser, making the whole pipeline faster.",
        "The cache is local now, making it easier to reason about.",
        "The change is small, making it more robust.",
        "The lock is per row, making it impossible for two writers to collide.",
        "The cache now lives beside the worker, allowing us to skip the round trip.",
        "The report ships on Fridays, giving them more time to read it.",
        "The old flags are gone, leaving you with one switch to learn.",
        # Nothing before the comma is inspected.
        "The flag defaults to `false`, which means nothing is written to disk.",
        "- **Cache is local**, which means the round trip is gone.",
        "We fixed the bug (the null check), which means the crash is gone.",
        # Either gap may hard-wrap.
        "We moved the checks into the build step,\nwhich means the errors show up first.",
        "We moved the checks into the build step, which\nmeans the errors show up first."
      ],
      examples_ok: [
        # "meaning" outside the closed set: the bare-noun gloss, the intention, the noun.
        "They count on with tatisitupe, meaning six.",
        "It is an old word, meaning caves.",
        "He left the room, meaning to come back before dark.",
        "She read on, meaning of the word aside, and let it pass.",
        "He shrugged, meaning no harm by it.",
        # The bare participles are ordinary English.
        "She left the room, leaving the door open.",
        "Cut the paper around the frame, leaving a margin for pasting.",
        "He handed over the keys, giving her a nod.",
        "The lid lifts off, allowing the steam to escape.",
        # A pronoun object with no closing word, or the wrong one.
        "Rub down the leather, making it as smooth as possible.",
        "The crowd parted, making room for more chairs.",
        "He pulled the cork, giving it time to breathe.",
        "He shut the door, leaving them to it.",
        "The porter took the trunk, leaving it with the station master.",
        # "-er" that is not a comparative, and a comparative that does not close the clause.
        "The rain kept up all week, making you wonder whether the trip was worth it.",
        "She turned the coat inside out, making it her own.",
        "They argued, making the same point over and over.",
        "The tide turned, making it matter less than before.",
        # A gerund list.
        "The work involves cutting, making and sanding the parts.",
        # A paragraph break is not a comma.
        "The checks moved into the build step\n\nWhich means the errors show up first."
      ],
      rationale: "The tail after the connective may say the head again in other words, or " \
                 "state a real consequence. The connective is visible and the restatement is " \
                 "not, so the rule cannot tell the two apart; it runs at info as a prompt, and " \
                 "the reader decides. In READMEs and design documents most hits restated the " \
                 "head (12 of 16); in reference documentation and incident reports none did " \
                 "(0 of 19)."
    ),
    Rule.new(
      id: "vague-attribution",
      category: "false-concession",
      severity: "error",
      confidence: "high",
      pattern: /\bsome\s+(?:critics|experts|observers|scholars|analysts)\s+(?:argue|say|believe|contend|maintain)\b|\bit\s+is\s+widely\s+(?:regarded|considered|seen|believed|acknowledged)\b|\bmany\s+would\s+argue\b/i,
      message: "Vague attribution ('some critics argue', 'it is widely…') — an AI hedging tell.",
      suggestion: "Name the source, or drop the appeal to unnamed authority.",
      examples_bad: ["Some critics argue the plan is deeply flawed."],
      examples_ok: ["Some people left the meeting early."],
      rationale: "Anonymous-authority hedging is a model habit for sounding balanced without a source."
    )
  ].freeze
end

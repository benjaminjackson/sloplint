# sloplint — spec

A CLI that scans prose for the tells of AI-generated "slop" and reports them as
linting notes. Think `proselint`, but narrowly aimed at the rhetorical tics and
puffery that mark LLM writing.

Primary consumer is an **agent** (Claude Code and friends) that runs sloplint,
reads the JSON, and rewrites the flagged text. Humans are the secondary
consumer. Every design choice below favors machine-readability and a help text
an agent can act on without guessing.

## The one test for every rule

The test has two halves, and they do different jobs. A rule exists when **a
reader shown a flagged unit agrees it should go, whoever wrote it.** The flag
has to be fair on its face, not fair because a model wrote it. Slop is bad
writing, and a habit is not excused because people share it. How often people
write the same thing, against how often models do, sets the rule's severity
(`warning` or `info`). It is a note about the rule, not a reason to cut it,
narrow it or turn it off.

sloplint is still not a general prose linter. Passive voice, weak adverbs,
comma splices and wordiness are proselint's and write-good's job. It hunts the
cadences, the puffery and the reflexive both-sidesing that a model produces by
the paragraph.

Two payoffs from holding this line: a low false-positive rate (so an agent can
trust a flag instead of second-guessing it), and no overlap with tools that
already do general prose well. When a rule is borderline, read its hits and ask
whether a reader would cut them; cut the rule if the answer is soft.

## Provenance: what may be committed

Finding rules means reading a great deal of other people's writing: slop in the
wild to spot a tell, careful human prose to check a candidate against. Reading it
is fine. Committing it is not. A regex carries nothing of the text it came from,
so the source never needs to enter the repository.

- **No corpus is committed**, on either side. Collection notes stay out of the
  repo.
- **`examples_bad` are written, not lifted.** When a real sentence is the only
  illustration on hand, rewrite it until it carries the pattern without carrying
  the original wording.
- **`examples_ok` may quote real prose, public domain only**, with the source
  named in a comment. The Moby-Dick and Federalist No. 44 fixtures are the model.
  A common idiom or a title is not a quotation and needs no such treatment.
- **`rationale:` says why the construct reads as AI-written, not how it was
  tested.** Corpus sizes and hit counts belong in the commit message, not the
  shipped text.
- **A reference corpus of human prose must be public domain.** Copyrighted text
  can't be redistributed, so a corpus built from it can't live in the repo, and
  neither can the false-positive check that depends on it.
- **The probe corpus is fetched, not committed.** `script/probe-raid fetch` pulls
  RAID (Dugan et al. 2024, MIT) into `.corpus/`, which is ignored. The script
  and the numbers it prints may be quoted in a commit message; the texts may not.

This repository is MIT-licensed, so anything committed is redistributable by
anyone. Writing the fixtures ourselves also means nobody's prose gets held up as
a specimen of slop, which is reason enough on its own.

## Prior art we're borrowing from

- **proselint** — subcommand CLI (`check`, `version`, `dump-config`), `--output-format full|json|compact`, LSP-style diagnostics (line/column/severity/code/message), config file, clean exit codes. We copy this shape.
- **vale** — markup-aware (skips code blocks, knows Markdown). We do a lighter version: every check skips fenced code and inline code.
- **write-good / alex** — naive regex rules, one module per rule. We keep rules as data, not code, so they're trivial to add.
- **Wikipedia's [Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing)** — the puffery category comes from its "words to watch" boxes, and its habit of grouping tells by the move they make rather than by word is the shape our categories follow.
- **[slopwash.com](https://slopwash.com)'s anti-slop ruleset** — a prompt-shaped catalogue of AI writing tells, and the prompt for the review that produced the current chat-register rules. We take its method, not its inventory: its vocabulary list (delve, tapestry, "nestled in the heart of") is calibrated to 2023–24 model output and didn't survive probing against writing since, so none of it ships. One family did, the false-intimacy preamble behind `if-im-being-honest`.

## Why build fresh instead of extending proselint

proselint is a general prose linter. Extend it and our AI-tell rules land next
to its checks for passive voice, clichés, and date formatting — a user who just
wants "does this read like a bot?" can't get that without running everything and
filtering. The narrow focus is the whole product, and folding into proselint
dilutes it on day one.

The practical cost is worse. Upstreaming our rules puts our release schedule at
the mercy of their review and their view of scope. Forking means maintaining a
whole prose linter to ship what is really a few hundred lines of regex. Both are
bad trades for the size of this thing.

And the part we actually care about — the agent-facing design (`explain` and
`rules` commands, the JSON schema as a fixed contract, the copy-paste recipe in
`--help`) — isn't in proselint. We'd be bolting it onto someone else's CLI (and
proselint is Python; we're Ruby). Writing our own shell is about a day, and
proselint already showed us
what that shell should look like. The hard part was never the CLI; it's the
rules and holding down false positives, and proselint helps with neither.

One additive move, not either-or: once the rules exist as data, we can also
package them as a proselint plugin, so people already using proselint get our
checks without us inheriting their codebase. Cheap, because the rules are
already pure data.

## Language & shape

Ruby 3.3+, **standard library only** (`optparse`, `json`, native regex). No gem
dependencies at runtime.

Rationale: rules are regexes; the whole thing is a scanner plus an output
formatter. A dependency-free `gem install sloplint` is the robust, boring
choice. The one exception is `check --judge`, which loads the separate
sloplint-judge gem and calls a model over the network; see `docs/JUDGE.md`. The name is free on RubyGems (taken on PyPI, so this also sidesteps the
collision). Ships a `sloplint` executable from `exe/` (claude.ai rejects a
plugin with a top-level `bin/`, and sloplint ships as a Claude Code plugin
too).

Package layout (standard gem):

```
sloplint/
  exe/sloplint             # thin shim: require "sloplint/cli"; exit Sloplint::CLI.run(ARGV)
  lib/sloplint.rb          # requires the pieces below
  lib/sloplint/version.rb
  lib/sloplint/cli.rb      # optparse, subcommands, exit codes
  lib/sloplint/rules.rb    # RULES: array of Rule (Data) objects — the catalog
  lib/sloplint/engine.rb   # Engine.scan(text, rules:, config:) -> [Note]
  lib/sloplint/output.rb   # format_human / format_json
docs/
  SPEC.md                  # this file
spec/
  rules_spec.rb            # each rule: >=1 positive, >=1 negative fixture
  cli_spec.rb              # exit codes, stdin, output formats
  spec_helper.rb
sloplint.gemspec
.rspec
Rakefile                   # rake spec
```

RSpec is a **development** dependency (in the gemspec's `add_development_
dependency`), so the runtime stays dependency-free unless `--judge` is passed.

## CLI surface

```
sloplint [GLOBAL] <command> [ARGS]

commands:
  check       scan paths (or stdin) and report notes   [default command]
  rules       list the rule catalog (human or --json)
  explain ID  print one rule's description, examples, and rationale
  version     print version

global options:
  -o, --output-format  full | json   (default: full)

check options:
  paths ...            files to scan; "-" or no paths reads stdin
  --markdown           still accepted; changes nothing (code is always skipped)
  --select IDS         only run these rules (comma-separated ids or categories)
  --ignore IDS         skip these rules
  --strict             run every rule, including the off-by-default ones;
                       their low-confidence notes are places to look, not findings
```

`check` is the default command. A first argument that is not a command name is
taken as a path, so `sloplint draft.md` and `sloplint -` both scan; a mistyped
command therefore fails as a missing file. Bare `sloplint` with piped stdin
also behaves as `sloplint check -`. This is the common agent path:
`cat draft.md | sloplint check -o json -`.

Deliberately left out of v1 (add when a real need shows up, not before):
`compact` output, `--min-severity`, `--max-notes`, color, `-q/--quiet`, and a
`--demo` flag (the slop fixture lives in `spec/` instead).

## Exit codes

Four codes carry the contract. A crash just exits nonzero on its own.

| code | meaning |
|------|---------|
| 0    | ran, **no notes** |
| 1    | ran, **notes found** |
| 2    | bad arguments / usage error |
| 3    | `--judge` only: the model backend could not be reached, no notes written |

Empty or whitespace-only input is exit 2, like a mistyped rule id: a scan of
nothing must not report as a clean scan. The text is tested before
the check blanks code, HTML comments, and URLs, so a file that holds only a fenced code
block still exits 0. Only when every source is empty.

## Note (the diagnostic object)

One match = one Note. JSON output is an array of these (or an object keyed by
path when multiple files are scanned). Under `--judge` the array or object sits
under `"notes"` beside a `"judge"` object with the backend name, request count
and token counts; see `docs/JUDGE.md` "Note".

```json
{
  "path": "draft.md",
  "line": 12,
  "column": 5,
  "severity": "warning",
  "confidence": "high",
  "rule": "no-x-no-y",
  "category": "cadence",
  "message": "\"No X, no Y\" chain (3 items) reads as AI cadence.",
  "excerpt": "No fluff, no filler, no jargon",
  "context": "The report was blunt. [No fluff, no filler, no jargon]. Nothing held back at all.",
  "count": 3,
  "rationale": "Asyndetic negation chains are a signature model cadence, near-absent from human prose at any length. A careful writer occasionally stacks two (and, rarely, more), but a model reaches for the pattern constantly.",
  "suggestion": "Cut the chain or make it one plain sentence."
}
```

- `severity` is what the construct costs the prose (`error`, `warning`, `info`);
  `confidence` is how likely the match is a false positive (`high`, `medium`,
  `low`). Two axes, not one: a cheap tell we are sure about and an expensive
  one we are guessing at no longer share a word.
- `line`/`column` are 1-indexed, pointing at the start of the match.
- `excerpt` is the bare match, nothing else. It is what `column` points at.
- `context` is the match bracketed inside ~40 characters of surrounding prose,
  whitespace collapsed, with `…` on any end that was cut. It exists because a
  bare `excerpt` says nothing useful when the match is one word or a lone em
  dash. A match already 40 characters long carries its own context, so `context`
  returns it alone rather than padding it out further. The window is sliced from
  the text as written, so it still shows real code and URLs here even
  though they were blanked before matching.
- `count` present when the rule counts items (the "badge" in the examples).
- `rationale` is the same text `sloplint explain` prints under `Why:` — why the
  pattern reads as a tell. `check` carries it on every note so an agent acting
  on a flag (or deciding whether to) doesn't have to shell out to
  `explain` first; that's the whole point of the field.
- `suggestion` is a short fix hint; agents may use it, humans see it too.

## Rule model

A rule is data, not a function. `rules.rb` holds an array of `Rule` objects
built with `Data.define` (immutable value objects, Ruby 3.2+):

```ruby
Rule = Data.define(
  :id, :category, :severity, :confidence, :pattern, :message, :suggestion,
  :examples_bad, :examples_ok, :count_group, :skip, :rationale
) do
  # sensible defaults for the optional fields
  def initialize(count_group: nil, skip: [], rationale: nil, **rest) = super
end

RULES = [
  Rule.new(
    id:          "no-x-no-y",
    category:    "cadence",
    severity:    "warning",                   # error, warning, info -- cost to the prose
    confidence:  "high",                      # high, medium, low -- false-positive risk
    pattern:     /.../i,                       # regex literal; add /m if multiline
    message:     "...",                         # may reference %{count}
    suggestion:  "...",
    examples_bad: ["No fluff, no filler, no jargon."],
    examples_ok:  ["No parking on Sundays."],   # must NOT match; asserted in tests
    count_group:  nil,                          # optional: capture group to tally
    skip:        [/real estate/i, /real time/i] # optional exclusions
  ),
  # ...
]
```

Adding a rule = appending one entry + one bad and one ok fixture. That's the
whole extension story. The only thing that plugs in is sloplint-judge, and it
plugs in by name: `check --judge` does a lazy `require "sloplint/judge"` and
exits 2 with an install hint when it is missing. See `docs/JUDGE.md`.

### Why Ruby literals, not JSON/YAML

The rules are data, but they live in a `.rb` array on purpose:

- **YAML** ships with Ruby, but regex in YAML is a string that has to be
  re-parsed and re-escaped — every `\b` doubled, no `/i` flags inline, and the
  good/bad fixtures drift away from the pattern they test.
- **JSON** is stdlib too but worse for regex: same escaping tax, no comments,
  no multiline patterns. Both external formats also need a load-and-validate
  layer that a Ruby array gets for free — a typo is a syntax error at require
  time, not a silent miss.

A Ruby array with real regex literals (`/.../i`) is the nicest place to *author*
regex — flags, comments, and fixtures all in one spot. The usual reason to move
rules to a file (non-devs editing them, third-party rule packs) isn't real yet.
If it becomes real, the migration is cheap precisely because the rules are
already pure data: write one loader, point it at a JSON dir, done.

Categories (for `--select`/`--ignore` by group). Every category names the
rhetorical move the construct makes, so a new rule goes where its move goes:

- `self-rating` — the writer grades their own prose or claim
- `closer` — closes by restating or announcing the point
- `cadence` — rhythm: repetition, parallelism, and the long-then-short kicker
- `puffery` — inflates the subject
- `false-correction` — corrects a reading nobody offered
- `false-concession` — performs balance or candour and gives nothing up
- `reader-address` — instructs or flatters the reader
- `borrowed-metaphor` — an engineering term applied to an argument
- `punctuation` — the mark itself

Two ratings, answering two questions. **Severity** is what the construct
costs the prose: `error` when the sentence is worse for it in any register
(the puffery family, the tautology closers, the self-ranking superlatives),
`warning` when it dates the draft as model output but the sentence still
says something, `info` when it is mostly harmless and worth knowing (the em
dash). **Confidence** is how likely a match is a false positive: `high` when
almost every hit is the real tell, `medium` when ordinary prose makes the
same shape often enough that an agent should read the rationale first, `low`
when the pattern cannot separate the tell from the ordinary use at all. The
`low` rules are the ones that stay out of the default run; `--strict`,
or naming one by its own id, turns them on. A rule is on by default when
its default-mode output in the engineering register (READMEs, design
documents, incident reports, reference documentation) is worth reading: either
most of what it flags is something a reader would cut or rewrite, whoever wrote
it, or it misfires rarely and what it catches is grating enough that a
dismissed flag costs less than a miss. A rule let in on the second condition
words its note as a question, not a verdict. A rule's entry
records how many hits were read and how many were fair. The catalog below tags
each rule's confidence, not its severity.

## Rule catalog (v1)

### self-rating

The writer grades their own prose or claim.

- `clean-x` — "a clean abstraction/distinction/framing", "clean line between"; `medium` confidence
- `clean-count` — "two/three clean parts/buckets/categories…"; needs a partition noun
- `cleanest-x` — "the cleanest framing/formulation", "cleanest way to put it"; noun list only
- `cleanly` — every "cleanly", by maintainer ruling; the frame-keyed versions (partition, contest result) each let the next frame through, and the engineering idiom ("applies cleanly", "exited cleanly") is flagged too. `high` confidence
- `honest-x` — "an honest comparison", "the honest framing"; short noun list; "answer", "assessment", "account" excluded as ordinary; superlative yielded to the rule below
- `most-honest-x` — "the most honest framing", "the most honest way to put it"; wider noun list than `honest-x`; no human nouns, so "the most honest person" stays out
- `honestly` — a word, then "honestly", then a full stop or comma; terminal position required; discourse-marker slot guarded ("and/quite/but honestly,"); no animacy test
- `worth-naming` — "worth naming/flagging/separating/spelling out"; skip "naming names"; yields to the rule below when a manner adverb follows; `medium` confidence
- `worth-saying-plainly` — "it's worth saying plainly / better put bluntly…", plus the bare "Put plainly," / "Said bluntly,"; sentence-initial; the bare branch drops "simply"/"clearly" so "put simply" and "simply put" stay clean
- `earns-its-place` — "earns its place/keep" (any possessive); possessive required; `high` confidence
- `does-a-lot-of-work` — "does a lot of work here/in that sentence", "a lot of heavy lifting"; plain "the heavy lifting" excluded
- `exact-exactly` — the reflexive intensifier: "that's exactly", "exactly right", "exactly the point", "the exact problem", "know exactly why"; matches the tell as a closed set of frames rather than matching the word and subtracting an allow-list; a measured quantity ("the exact diameter", "the exact CPU time") is silent by construction. `medium` confidence
- `genuinely` — any "genuinely"; `low` confidence, off by default; no narrowing holds. Read in the engineering register (407,875 words in four registers, code blanked): 0 hits, so 0 read and 0 fair, too few to decide, and it stays off.
- `the-punchline-is` — "the punchline is/:/?", "the honest answer/version is"; "short version" left out; ordinary writing
- `announced-takeaway` — colon-led label: "The pattern/lesson/takeaway…:"; sentence-initial
- `cataphoric-teaser` — the forward-pointing tease, sentence-initial, in three closed frames: an optional forward demonstrative ("here's", "here is", "this is", with one lead-in word allowed: "So here's"), a noun slot (what / the part / the thing / the bit / the secret), a scarcity subject (nobody, no one, most X, few people, hardly anyone, almost nobody, people), up to two adverbs, and a verb of telling, getting wrong, talking about, admitting or noticing: "Here's what nobody tells you about hiring.", "The part most people get wrong is the rollback." Without the demonstrative the sentence must reach a copula or a colon ("What nobody tells you is…"), since "What nobody tells you gets forgotten." is a report, and "they" is allowed only after a demonstrative, since a bare "What they don't realize is" refers to the people in the story. "That's what nobody understands" points backward and is left alone.

### closer

Closes by restating or announcing the point.

- `thats-the-whole` — "that/this is the whole point/game/thing…"; also value and fix, the closers agents write in technical prose, when they end the sentence or the paragraph or run into a closer's tail word; either apostrophe; `is-the-whole-x` yields the same list
- `is-the-whole-x` — any subject + "is the whole/real/actual/entire N" (tell, point, test, work, …); opens on the subject word; yields only the exact sentences `thats-the-whole` and `is-the-entire` own; interrogative subjects out; "only", "deal", "thing", "cost" left out; `medium` confidence
- `is-the-entire` — "X is the entire point/game/business model"
- `the-entire-is` — "the entire point/game/… is" (flip of above)
- `thats-how-x` — sentence-initial "that's how…"
- `thats-the-tension` — sentence-initial "that's the tension/bet" as a closer; noun must end the clause; "tradeoff"/"catch" excluded
- `right-up-until` — "right up until it doesn't/isn't/stops/breaks"; bare "until it doesn't" excluded
- `and-nothing-else` — trailing ", and nothing else/more/further", ", and no more"; tail must close the sentence; comma required; bare "no more" needs "and"; "?" excluded
- `nothing-else-frag` — the same exclusion as a fragment: "Nothing else."; sentence-initial capital; semicolon excluded; must be the whole sentence; "No more." left out
- `bare-equative` — sentence-initial "The N (here) is (not) the …" with an abstract head noun; the-x-is-the-x's head list, so concrete heads are out; the copula (is, is not, isn't) must be followed by "the" and a lowercase word, so predicate adjectives, indefinites, pointing complements ("the same/one/first/…") and proper nouns are out; a list marker may open it; `medium` confidence
- `trailing-restatement` — comma plus "which means", "which is to say", or "meaning" opening on one of a closed set of determiners and pronouns; or one of four participle frames with a pronoun object and a closing word ("making it easier", "allowing us to", "giving them more", "leaving you with"). The closer on "making" is a comparative that ends the clause or leads into "to", "for" or "than". Nothing before the comma is inspected, so a gloss ("_ma_, which means hand") matches; the bare participles ("leaving the door open") never do. The pattern sees the connective, not whether the tail restates the head. `medium` confidence, `info` severity, on by default by the maintainer's decision rather than the fair-hit gate: the note is a prompt for the reader to judge each tail. Read in the engineering register (407,875 words in four registers, code blanked; at most 10 hits shown per register): 45 hits, 35 read, 12 fair (READMEs 6 of 6, design documents 6 of 10, reference documentation 0 of 10, incident reports 0 of 9).
- `and-what-it-should` — ", and what it should." — a second "what" clause closing on a bare modal or a negated auxiliary; comma, conjunction and full stop required; the affirmative copula and do-verb ("what he does.") are complete clauses and out; a question is out

### cadence

Rhythm: repetition, parallelism, and the long-then-short kicker.

- `no-x-no-y` — 2+ comma-separated "no …" items in a row; counts items
- `no-x-no-y-frag` — the same cadence as sentence fragments ("No fluff. No filler."); counts items; `medium` confidence
- `did-not-x-did-not-y` — 2+ "did not …"/"didn't …" in a row; counts items
- `one-x-one-y` — 3+ comma-separated "one X" items standing on their own; counts items; must open a sentence or follow a colon, so a chain after a verb is counting; items letter-led; the distributive "one for …" skipped; a pair never flags
- `from-x-to-y-chain` — 2+ comma-separated "from X to Y" spans; counts spans; operands open with a letter, so ranges are out; skips the relay ("to B, from B") and the reduplication ("from X to X")
- `same-determiner-chain` — 3+ comma-separated items opening on the same determiner or quantifier (every, each, your, more, …); backreference; counts items; "one" and "no" left to their own rules; the narrative possessives (my, his, her, their, its) left out; items lowercase-led, so proper nouns are not a chain; `medium` confidence
- `real-x-real-y` — the same "real" used twice attributively in one sentence, in front of two different nouns: "real API calls … real credentials"; needs no noun list -- narrowed by requiring two attributive uses of the intensifier naming two different things; a hyphen on either side of "real" (real-time, non-real) takes it out of the running; a closed list drops the fixed senses (real time, real-world, real numbers/roots, real user (monitoring), real estate, real money) and the function words that continue a predicative "is real"
- `epistrophe` — two clauses ending on the same two-word phrase, the second closing the sentence; two backreferences, so the phrase may be hard-wrapped; no article-led phrase, second word 4+ letters, second clause 5–60 chars with no internal punctuation and capped whitespace; `medium` confidence. Read in the engineering register (407,875 words in four registers, code blanked; at most 10 hits shown per register): 21 hits, 20 read, 11 fair (READMEs 0 of 1, design documents 7 of 7, reference documentation 3 of 10, incident reports 1 of 2), so it runs by default
- `phrase-echo` — the same three words again within about 400 words; backreference in a lookahead, so the match is the first occurrence; each word 4+ characters and lowercase-led, one of them 6+ letters with nothing but letters, so function-word runs, contractions, proper nouns and Title Case headings are out; a repeat that opens on a quote mark, backtick, emphasis marker or hyphen is out; the gap crosses paragraph breaks but not a list item, a table row or 80+ non-word characters; off by default; `low` confidence. Read in the engineering register (407,875 words in four registers, code blanked): 744 hits, 40 read with the repeat shown. They were not marked one by one; the maintainer judged the rule unreliable there, because a technical document repeats a phrase on purpose so the reader sees a thing named the same way, and that verdict keeps it off
- `is-is` — doubled copula: "what it is is …", "the thing is, is that …"; comma optional
- `the-x-is-the-x` — "the X … is the X …": the same abstract head noun on both sides of the copula; backreference; closed list of heads that cannot name an object (key, cost, unit are out); the clause between is capped at 50 chars and may not hold a comma, semicolon or colon; the second head must be followed by a preposition, determiner, quantifier, pronoun, plural noun or punctuation, so compounds are out; "isn't" counts
- `the-x-is-not-the-x` — "the X … is not the X …": any head noun on both sides of a negated copula (is not, isn't, was not, were not); backreference; the clause between is capped at 50 chars and may not hold sentence punctuation, a comma, semicolon or colon; "of" after the second head and "the same X" are out, since both name the difference; the-x-is-the-x's abstract heads are skipped so each sentence is reported once; `medium` confidence
- `rule-of-three` — three single-word comma items ending a sentence (`medium` confidence). It runs by default by the maintainer's decision rather than the fair-hit gate, because the note asks the reader to judge each triplet: keep it when it names three real things, rewrite it when the third item is there for cadence.
- `everyone-nobody` — the comma-spliced antithesis on quantifier subjects: one clause opens on everyone/everybody, the other on nobody/no one/none or "one N", joined by a bare comma, the second closing the sentence ("Everyone wants the dashboard, nobody maintains it."). A conjunction, a period, or the same subject twice is not a hinge; "one of/by/per", a measure, a proper noun, "none of which" and "none louder than" are not second subjects; clauses are capped at eighty characters.
- `short-run` — three consecutive sentences of thirty characters or fewer, each letter-led and closing on a full stop, no quotation marks or digits, no lone-letter labels (either case, though a possessive is not one) or abbreviations, starting at a real sentence boundary (never on a wrap continuation), crossing a hard wrap but not a paragraph break; `medium` confidence. A list marker may open a run but never sit inside one, so consecutive bullets are a list — the marker set covers glyphs, the literal "o" plain-text documents use as a bullet, and numbered and lettered items. Two whole-run exclusions keep document furniture out, each a property of the run rather than of any sentence in it: three single-word sentences in a row is a citation line ("Natl. Inst. Stand. Technol."), and three lowercase-led sentences in a row is transcribed speech ("we all get gas. we go to divert to Albany."). One single-word sentence is the archetypal kicker and stays, and a run that reaches a capital anywhere is prose, so identifier-initial writing ("npm was slow. git blame helped. We moved on.") is untouched. One is a question; a draft that repeats it is the tell.
- `mic-drop-closer` — a sentence of 60+ characters, then a paragraph-final closer of two to eight words opening on a **quantifier** (Nothing, Most, None, Everything, Everyone, Nobody, Then, Neither, Both): "Nothing here needs a new login."; `medium` confidence. The bare demonstratives (That, This, It) were in the list and are out: procedural writing ends a step with one as a matter of course ("This completes the roughing operations."). A blank line or the end of the text must follow the closer; both sentences may be hard-wrapped; whitespace runs in the long sentence are capped so blanked Markdown cannot make it, and the long-sentence prefix is an atomic group so an unpunctuated stretch cannot send it into catastrophic backtracking. The note points at the closer. One means nothing; a draft where it repeats is the tell.
- `bare-auxiliary-closer` — the same long-sentence-then-short-closer shape as `mic-drop-closer`, but the tell sits in the verb rather than the subject: the closer's verb phrase is elided down to a bare auxiliary with no object, "The agent did."; `medium` confidence. No subject list is needed — a one-to-three word subject runs straight into a bare `did/does/do/was/were/is/are/had/has/can/could/would/will/should/might/must` (contracted forms included) and a period, and the closer must be the last thing in the paragraph, same as `mic-drop-closer`, so a closing quotation mark after the period excludes quoted dialogue the same way `short-run` excludes it. A negative lookahead drops a closer that still holds "what", "that", "which", "who", "why" or "how", since those introduce a subordinate clause supplying its own complement rather than an elided one ("Nobody knew who did." asks who did it). Reuses `mic-drop-closer`'s long-sentence prefix rather than a second copy of it. One means nothing; a draft where it repeats is the tell.
- `punch-sentence` — the same long-then-short shape in the middle of a paragraph, where the closer rules refuse it: after the shared sixty-character prefix, a verbless beat of one to three words closing on a full stop, then one or two spaces and a sentence of forty or more characters on the same paragraph ("…three nights running that week. Not anymore. The job now checks…"); `info`, `medium` confidence. The beat is one of two closed shapes: a negator (Not, No, Never, Nothing, None) followed by up to two lowercase words, or a single capitalised word of five letters or more ("Simple."). The stop before the beat may not close a capitalised word of one to four letters or a lone lowercase letter, so a title, an initial or a case citation ("Mrs. Cadaver.", "John F. Kennedy.", "Swift v. Tyson.") never yields a one-word sentence. Short clauses with a subject ("He agrees.", "Dawes refuses.") are how plot summaries and news briefs move and are not matched; a one-word imperative in procedural prose ("Drain.") is, at about one per 25,000 words of recipes. A run of short sentences is `short-run`'s, and a paragraph-final beat is `mic-drop-closer`'s or `bare-auxiliary-closer`'s.
- `np-fragment-and` — a whole sentence made of two noun phrases and an "and", opening on A/An/One at a sentence start or after a list marker ("A named owner and a quarterly review."). One to three words a side, no auxiliary or modal anywhere (contractions included); a lexical verb is invisible, so "A car and a truck collided." flags, which is why it ships at `medium` confidence.
- `negative-subject` — a negative pronoun (Nothing, Nobody, No one, None) as the subject of a clause, where the clause also carries one of two structural markers rather than stopping at a bare subject and verb ("Nothing happened.", "No one knows." are not matched; a regex cannot tell a lexical verb from any other word, so the narrowing comes from what surrounds the subject). A clause starts at the beginning of the text, after `.;:!?` or a line break, or after a coordinating conjunction (and, but, or, so, yet, nor) — the one addition to `actually-not-x`'s clause-start set, since a conjunction can open a second clause inside one sentence; the other frame stays off the conjunction start, since "and" more often joins two noun phrases in one clause than two clauses. Either frame's clause-start may also open on one or two markdown emphasis characters (`*` or `_`), so a sentence set off in bold or italics is still read from its first word. What ends a frame is a full stop, or a clause break (a comma before a coordinating conjunction, or a bare comma, semicolon or colon): a flagged clause need not be the sentence's last. The two frames: two negative-subject clauses joined by "and", the first predicate's word count excluding "and" itself so an atomic group can't swallow the separator ("Nothing is deployed and nothing is queued."); a negative-subject clause whose object carries its own negated relative clause, the negation the full closed set of auxiliaries and contractions — does/do/did, has/have/had, is/are/was/were — with the first predicate excluding "that" for the same atomic-group reason as frame 1, and up to ten words between the negation and the clause end so a longer relative clause still closes the match ("nothing gets merged that does not get reviewed."); `medium` confidence. A third frame is "No" plus a common noun as the subject ("No vendor holds a contract."): capital "No" at a clause start, conjunctions included, then a lowercase word other than "one" and at least three more words before the sentence ends, since a shorter run is usually a fragment or a sign ("No answer.", "No parking on Sundays."); it is case-sensitive, so a lowercase "no" inside a clause is left alone. Read in the engineering register (407,875 words in four registers, code blanked; at most 10 hits shown per register): 23 hits, 21 read, 14 fair (READMEs 4 of 8, design documents 7 of 10, reference documentation 3 of 3, incident reports no hits), so the frame runs by default. Leaving out the short runs drops five fair hits and one that was not, which leaves 9 of 15. One other frame was probed and cut: a bare pronoun with a prepositional phrase before the verb ("Nobody on the on-call page owns the service.") is indistinguishable from a real, specific absence with the PP naming its scope ("Nobody on the team has reviewed the migration yet.").

### puffery

Inflates the subject.

- `puffery-words` — boasts a, vibrant, rich (history/cultural/tapestry), nestled (gated to a following in/among/between, so the literal verb — a head nestled against a shoulder — doesn't count), in the heart of (gated to a place object), groundbreaking, renowned, diverse array, breathtaking, natural beauty, stands as a testament, indelible mark, deeply rooted.
- `rich-tapestry` — "rich tapestry", "tapestry of".
- `vital-role` — "plays a (vital/crucial/pivotal/significant/key) role".
- `stands-serves-as` — "stands as / serves as", "is a testament/reminder to".
- `underscores-highlights` — "underscore(s)" + determiner and "underscored/underscoring" anywhere (the emphasis verb); "highlights/emphasizes its (importance/significance)" stays narrow.
- `impact-noun-vague` — an intensity adjective plus "impact" (significant, real, meaningful, lasting, massive, huge, profound, big and the rest), or "make/have an impact". "positive" and "negative" stay out: they name a direction, which is more than the intensity words do. "statistically significant impact" is skipped — that one is a finding.
- `trailing-significance-participle` — comma plus a participle from a closed verb list (highlighting, showcasing, reinforcing, shaping, enhancing, cementing, solidifying, embodying, fostering, facilitating, signalling, driving, representing, reflecting, marking, contributing, illustrating, demonstrating, emphasising, echoing, affirming), the clause a model hangs off a sentence to say what a fact means. Guards drop gerund lists and "signalling to". The last ten were out because people write them in the same position, often with a person as the subject, which the pattern cannot see. Read in the engineering register (407,875 words in four registers, code blanked), they made 5 hits, all read, 4 fair (design documents 1 of 1, reference documentation 3 of 3, incident reports 0 of 1), so they are in. The rule makes 8 hits there. `underscoring` is left to `underscores-highlights`.
- `abstract-lives-in` — an abstract noun that "lives/sits in/between/inside/…"; closed subject list; capitalised subjects skipped; "with" (responsibility), "at" (quantity), "lies in" and "resides in" left out; `medium` confidence

### false-correction

Corrects a reading nobody offered.

- `not-just-x-but-y` — copula + "not just/only/merely/simply/solely X … but (also) Y", plus "not because X, but because Y". Requires the escalation word.
- `not-x-but-y` — the bare corrective "is not X but Y" with no escalation word; `medium` confidence, because the corrective/concession distinction is syntactic and the pattern can only approximate it.
- `not-by-x-but-by-y` — the corrective anchored on a repeated preposition rather than a copula: "not by A, but by B", "not from A but from B" (by, for, from, with, about, in, on, at, to, of, through, because of, out of); `medium` confidence. The B side must repeat the A preposition, A is capped at six words, and B may not open with a pronoun. Every corpus hit is the real shape written by a person, which is why it sits at `medium` confidence rather than being narrowed further.
- `isnt-x-its-y` — the corrective with no conjunction: a negated copula, then a second clause that supplies the replacement ("It isn't the tool. It's the habit."), joined by a period, semicolon, comma, or dash; `medium` confidence. Neither complement may open with a pronoun, possessive, preposition ("about" excepted), degree word, or predicate adjective, which keeps out ordinary two-part contrast; some hits are still the same shape written by a person.
- `x-not-y` — the corrective turned round: the true half first and the rejected half trailing after a comma ("That's a collection gap, not a clean bill."); `medium` confidence. The subject is a deictic or an abstract head noun, each half is at most four words and opens lowercase on neither a preposition nor a degree word, the rejected half is not a pronoun and ends the clause. Reference docs use the shape to head off a real misreading.
- `question-isnt` — "the question isn't/is not (whether|if|how|what|why|who) X, it's/but Y"; `medium` confidence. The resolving clause is required, so a plain rhetorical question never matches; "the real question is" is excluded.
- `less-about-more-about` — "it's/this is/that's less about X (and) more about Y", also "… than about Y"; `medium` confidence. Both halves of the frame are required, and the subject slot is limited to the pronouns.
- `actually-not-x` — "actually" and a trailing "…, not X" in one clause; the comma before "not" must be the first comma of the clause and must follow a word, so a fronted setup ("Despite the name, …") and a parenthetical both drop it; never crosses a line break; bare "actually" and "not actually" both left out
- `dont-verb-it` — "Don't call it X. Call it Y." (negated verb+it, same verb+it)

### false-concession

Performs balance or candour and gives nothing up.

- `two-things-true` — "two/both things can be/are true"; count fixed at two
- `none-of-this-is-to-say` — "none of this/that/the above is to say"; every other "not to say" phrasing excluded
- `is-real-and-not` — "the X is real, and/not…", "is the real … and it"; skip "real estate/time"; `medium` confidence
- `not-nothing` — copula + "not nothing" litotes, any subject; skip personal/there subjects
- `vague-attribution` — "some (critics/experts/observers) (argue/say/believe)", "it is widely (regarded/considered/seen)", "many would argue".
- `if-im-being-honest` — "if I'm/we're (being) honest", "honestly, the answer/truth"; plain "to be honest" and "I'll be honest" excluded
- `and-thats-fine` — "And that's fine/okay." as a whole sentence; "and" required; must open and close the sentence

### reader-address

Instructs or flatters the reader.

- `you-already-know` — "you already know" (+ the answer / standalone)
- `sit-with-that` — "sit with that/this/it", "sit with the discomfort"
- `hold-onto-that` — sentence-initial "hold onto/on to that/this"; imperative only
- `notice-what` — bare sentence-initial "Notice what…"; yields the "there" frame to the rule above; "how" excluded; `medium` confidence
- `notice-what-there` — "notice what X did there", "read that again"; sentence-initial
- `quip-question` — the verbless opening question ("No invite?", "New to the tool?", "Still stuck?"): sentence-initial, one of a short list of opening words, one to four more words, no auxiliary or contraction, closing on the question mark; "Need" and "Want" are left out as elided verbs; `medium` confidence, because people ask the same shape in conversation.

### borrowed-metaphor

An engineering term applied to an argument.

- `load-bearing` — "load-bearing" outside its construction sense; skip building nouns either side
- `failure-mode-here` — "the failure mode here is"; deictic required; bare "the failure mode is" excluded
- `intersection-of` — "the intersection of X and Y" as positioning; skip street corners, geometry, set arithmetic, airfield surfaces (runway, taxiway, apron), matrix rows and columns, and operands shaped like a US route designator ("US-27A") or a quadrant plus house number ("NE 140th Court")
- `impact-verb` — "impact" used as a verb ("the outage impacted 4,000 accounts"); needs an auxiliary or subject pronoun for the base form; "to impact" requires a following object, so the preposition ("prior to impact") stays out; skip the medical and soil sense of "impacted", the struck object of a real collision ("impacted terrain"), the fixed compounds, and hyphenated forms
- `impact-noun-bare` — "the impact of X", "measure the impact" — `medium` confidence; needs a measuring verb in front or "of" behind; skip the collision sense and the fixed compounds

### punctuation

The mark itself.

- `em-dash` — any em dash; `medium` confidence.
- `em-dash-overuse` — 3+ em dashes in one paragraph; `high` confidence.

## Markdown handling

Code is never linted. Every check blanks out fenced code (```` ``` ````), inline code (`` ` ``), HTML
comments (`<!-- -->`), and URLs before scanning, replacing them with same-length whitespace so line/column
stay correct. `--markdown` is still accepted and changes nothing. Code is skipped everywhere by
default: `Engine.scan` blanks it too unless a caller passes `markdown: false`.

## Agent-first help text

This is a first-class requirement, not an afterthought.

- `sloplint --help` opens with a one-line what-it-does, then a **copy-pasteable
  agent recipe** block:

  ```
  # Recommended for agents:
  cat FILE | sloplint check -o json -
  # exit 0 = clean, 1 = notes found, >1 = error
  # each note: {path,line,column,severity,confidence,rule,category,message,excerpt,context,rationale,suggestion,count}
  # (count is present only for the rules that tally items)
  ```

- Every option has a full-sentence help string (no telegraphic fragments).
- `sloplint rules` prints the catalog: id, category, severity, confidence,
  one-line description — and with `--json`, the machine version an agent can
  enumerate, including each rule's `severity`, `confidence` and `rationale`.
- Naming a category in `check --select` runs only that category's non-low
  rules; naming a rule's own id runs it regardless. `--strict` alone runs the
  whole catalog, low-confidence rules included; with `--select` it only widens
  the named categories to include their low-confidence members.
- `sloplint explain no-x-no-y` prints the rule's message, rationale, a bad
  example and an ok (non-matching) example. Agents call this to decide whether a
  flag is worth acting on.
- JSON output is stable and documented here; the schema is the contract.
- `--help` epilog links to `sloplint explain` and `docs/spec.md`.

## Testing

RSpec (dev dependency), run via `rake spec`.

- Every rule ships `examples_bad` (must produce ≥1 note) and `examples_ok`
  (must produce 0). `rules_spec.rb` iterates the catalog and asserts both — a
  new rule without fixtures fails CI.
- `cli_spec.rb` covers: exit codes (0/1/2), stdin path, `-o json` parses and
  matches the schema, `--select`/`--ignore`, code is skipped with or without `--markdown`.
- A built-in slop fixture doubles as an integration example (known note count).

## Explicitly out of scope for v1

- Config files (`.sloplintrc`). Add when someone needs per-project rule tuning;
  `--select`/`--ignore` cover the common case first.
- LSP server mode, editor plugins, autofix/rewrite. sloplint *flags*; the agent
  rewrites. Autofix is a separate tool if ever.
- Non-English. Languages other than English are a v2 conversation.
- Grammar-frequency tells from the corpus-linguistics literature. Reinhart et
  al. (PNAS 2025) measure GPT-4o at 2.1 times the human rate for
  nominalizations and 2.6 times for "that" relative clauses on a subject noun
  ("a framework that enables real-time analysis"). Both shifts are real in RAID
  and in Claude Sonnet 5 text generated from RAID's prompts, and neither is a
  shape a regex can flag. A single that-relative is ordinary English ("a move
  that is likely to put a dent in its accounts", human BBC news) and human
  news carries one every 650 words; two in one sentence separate no better,
  and flagging either pushes a writer toward the nominalization instead.
  Nominalization is a density, not a sentence shape: five or more suffix nouns
  in one sentence fires on human abstracts at the 2023 model rate, and 50k
  words of README prose gave 22 hits, every one a bullet list or feature
  table. Both belong to a judge that reads a paragraph, not to this catalog.
  Sentence-initial clausal subjects ("That the cache was stale is not in
  dispute.") were also tried and are near zero on both sides everywhere.
- ML/embedding-based detection. This is a regex linter on purpose — fast,
  explainable, zero-dependency. Statistical detection is a different product.
- Scraped corpora. Platform terms prohibit automated collection, and finding a
  repeated shape needs hundreds of samples rather than millions, so collection
  stays manual. Analysis is offline development work either way; the shipped
  runtime stays regex plus stdlib.

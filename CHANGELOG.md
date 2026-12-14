# Changelog

All notable changes to this project are documented here. Format loosely
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## sloplint-judge

### [Unreleased]

- New sentence rule `self-credit` (`info`, `low`): flags a sentence
  that credits the document or its writer with a stance or a virtue, such
  as being fair, withholding a verdict or leaving it to the reader, instead
  of saying something about the subject. Scope statements, absences stated
  as findings, one-sentence signposts, a writer's apology, thanks or
  values, advice to the reader, and bylines and sign-offs pass.

### [0.4.0] - 2026-12-11

- `--strict` is removed, and passing it is a usage error (exit 2) that names
  the replacement. `--min-confidence low|medium|high` takes its place.
  The default, `low`, runs every rule and keeps the answers the model was
  unsure of; `medium` leaves out the low-confidence rules and answers;
  `high` runs only the high-confidence rules and keeps only answers in
  the high band. A rule named by id in `--select` runs at any level.
- Each request is asked once. A default run no longer asks a second time
  before it reports a note, and the JSON `judge` block no longer carries
  `notes_left_out`.
- `device-before-claim` no longer flags a sentence that reports which of
  several parties did something, or that only one did, unless it claims that place is the one that matters.
- `positive-form` passes an absence stated as a property whatever the
  thing is: a group, a person or a log as well as a product, and a
  sentence that opens with "there is no". A verb that performs an absence
  ("publishes no budget") still flags.
- `maxim`, `names-nothing`, `stock-figure`, `device-before-claim` and `positive-form` no longer flag a sentence that reports what a named or described person said, quoted or in reported speech. A tagline or script line the document writes for someone to say still flags in `maxim`, `stock-figure` and `device-before-claim`.
- `mirrored-opposites` no longer flags a sentence that reports what a named or described person said, quoted or in reported speech. A tagline or script line the document writes for someone to say still flags.
- `device-before-claim` also passes reported speech in the present or habitual tense ("X says", "X likes to say"). A saying credited to nobody in particular ("as they say") still flags.
- New sentence rule `made-up-term` (`info`, `low`, off by default): a
  phrase the writer made up and uses as the name of a thing, a step or a
  check, which nobody in the field says and the reader cannot look up.
  Ordinary English, a term of art however specialized, a proper name or
  identifier, and a term the text defines pass.
- The heading rules no longer flag a heading that sums up its section. `reframe-heading` passes a named subject's measured change and flags a claim followed by a denial of a rival ("X, not Y"). `pitch-heading` passes a finding stated with its subject and count. `generic-heading` and `reading-guide-heading` pass a placeholder heading with nothing under it.
- A default run now asks the sentence rules about every sentence of every paragraph and sends no triage question. Before, a sentence in a paragraph of three or more sentences that no paragraph rule and no triage answer flagged was never asked, so a default run missed notes. It sends more requests than before.
- `name-the-thing` no longer flags "the former" or "the latter" after two
  things just named. It still flags a stand-in noun for a named thing, an
  allusion to a side it never names, and a document pointing at itself.
  It stays off by default.
- `dressed-pair` asks first whether the sentence sets two things side by
  side, and gives "no pair" its own level. A sentence that refers back to
  two things to say what is true of them now passes. It stays off by
  default.
- `mirrored-opposites` now runs by default, at `medium` confidence. Its
  question asks first whether the sentence sets an all-word against its
  negation, and gives "no such pair" its own level, so a plain "X, but
  not Y" no longer reads as a pair of opposites.
- `said-before` asks whether the reader has already been told what the
  sentence says, and gives a sentence that refers back but adds something
  its own level. Headings, labels, captions, sign-offs and fragments now
  pass. It stays off by default: of 16 random hits from 31 in a default
  run over 101,000 words of engineering prose, 5 were fair.
- `corrective-contrast` now runs by default, at `medium` confidence, with a
  question that names the contrast frames, and a note that asks whether a
  reader believed the denied half. In a default run over 101,000 words of
  engineering prose, 7 of its 8 hits were fair.
- `padded-series` now runs by default, at `medium` confidence. Its question
  asks first whether the sentence has a series, and gives "no series" its
  own level. In a default run over 101,000 words of engineering prose, 9 of its
  11 hits were fair.
- A rule now runs by default when its default output is worth reading:
  most of its flags are fair, or it misfires rarely on a tell grating
  enough that a dismissed flag costs less than a miss. The five-hit
  minimum is gone.
- `matched-shape` is split into two rules, each asking one question:
  `corrective-contrast`, a contrast whose denied half denies nothing a
  reader held, and `padded-series`, a pair or triple of near-synonyms.
  Both are off by default (`low`).
- `stated-stakes` now runs by default, at `medium` confidence. Read in the
  engineering register, 13 of the 18 hits were fair, so the fair-hit gate
  puts it on. Severity stays `info`.
- Code is never linted. `sloplint-judge check` now blanks code, HTML
  comments and URLs, and drops front matter, indented code blocks and lone
  HTML or code-span lines, on every run, as `--markdown` used to. The flag
  is still accepted and changes nothing. `Judge::Engine.scan` now defaults
  to `markdown: true` too, so `script/calibrate` and `script/score-labels`
  skip code; pass `markdown: false` for the old reading.
- `docs/SPEC.md`, `docs/JUDGE.md` and `CLAUDE.md` now state one gate for
  every rule. A rule exists when a reader shown a flagged unit agrees it
  should go, whoever wrote it. It is on by default when more than half of
  the hits read in the engineering register are fair. How often people
  write the same thing, against how often models do, sets severity and no
  longer decides whether a rule ships. `same-weight`, `name-the-thing`,
  `dressed-pair`, `mirrored-opposites` and `said-before` now give their
  fair share as the reason they are off by default. No rule's pattern,
  confidence or severity changed.
- `positive-form` now flags a choice already made that names the option
  turned down and gives no reason ("We went with the managed queue, not a
  self-hosted broker."). Before, any sentence that said it stated a
  decision passed, so a contrast written with "chose" was never flagged.
  A decision that gives its reason still passes, and so does a stated
  assumption. Design documents
  get a few more notes. Asked once about each of 858 sentences with not,
  rather than or instead of in public design documents, the rule flagged
  448 before and 463 after in one run, and 447 and 464 in a second.
- New judge rule `said-before` (`info`, off by default): a sentence that
  says again what the text above it under the same heading already said,
  such as a closing sentence that names a term an earlier paragraph
  already defined. `--select said-before` or `--strict` runs it. To make
  this possible, every sentence request now also carries the paragraphs
  above the sentence's paragraph under the same heading, up to 1,500
  characters; a list item, a table cell or a callout gets none. On a
  12,400-word document a plain run sent about 6 percent more input tokens.
- A plain `--judge` run now asks the judge a second time about each
  paragraph or sentence that got a note, and reports the note only when
  the second answer gives it too. The judge does not always give the same
  answer to the same question, so before, a note could show in one run and
  not in the next. stderr says how many notes were left out, and `--strict`
  still shows them all with one ask. A plain run on this README went from
  135 requests to about 168, and from $0.024 to about $0.026.
- `positive-form` now runs in a plain `--judge` run. Before, only
  `--strict` or `--select positive-form` ran it. Its question is unchanged.
  A plain run on this README went from 126 requests to 135.
- The judge now reads a list item that holds a sentence, and a blockquote
  that opens as the writer's own note (`> [!NOTE]`, `> **Warning:**` and
  the like). Before, every list item and blockquote was dropped, so a
  sentence in a bulleted list was never asked about. A list item that is a
  label ("owner: ops"), a fragment with no closing punctuation, or a
  definition entry ("`url` - The full URL to your site.") still drops, and
  so does any other blockquote. Table body cells that hold a sentence are
  read too, except in a reference row whose first cell is only a name
  (`cwd`, a linked code span, a bold term). Each kept unit stands alone and
  gets the sentence rules, not the paragraph rules. Documents written in
  bullets send more sentence requests: across 342 gem READMEs, about one
  more request per 12 words of bullet text.

### [0.3.0] - 2026-11-23

- A default `--judge` run now asks the sentence rules about a long paragraph
  that no paragraph rule flagged when a triage question, asked in the same
  paragraph request, finds a sentence doing one of the things they look for.
  Before, a stock figure, an unnamed authority or a verdict in the middle of
  an otherwise plain paragraph was never asked about. The triage question is
  not a rule and makes no note. Default runs send more sentence requests;
  how many more depends on the prose (see docs/JUDGE.md "Cost and speed").
- `stock-figure` and `device-before-claim` no longer flag a quotation that
  reports what someone said. `device-before-claim` also passes a sentence
  that reports an event or a result, even when it sets two sides against
  each other. Both narrowings cut the notes the triage question added on
  human news by more than half.
- `stock-figure`'s suggestion now says to keep a figure when the literal
  words lose something, or when the reader's field uses it as the plain name
  for the thing.
- New paragraph rule `set-piece` (`info`, `medium`): a paragraph with a
  sentence anywhere in it that makes its point through a device -- a
  reversal or mirror built as a line, a slogan, a maxim, a coined figure
  or a payoff line. A line in quotation marks counts when the document
  writes it for someone to say; a quotation reporting what someone already said
  does not.

### [0.2.0] - 2026-10-13

- New sentence rule `positive-form` (`info`, `low`, off by default): a claim
  made by denial instead of a plain positive statement (Strunk and White,
  rule 15) --
  a correction with "not", "nothing" or "nobody" as subject or object, or an
  instruction not to do something. A negative outside the claim passes: a
  condition, a bound, a fixed name, a standard's MUST NOT, quoted speech, or
  a denied option a decision names on its way to a different one. A verb
  that performs an absence ("publishes no salary band") still flags; an
  absence stated as a property of the thing ("has no salary band", "without
  a salary band") passes, and so does an expected behavior denied on its own
  ("does not retry") with nothing set against it. A routing instruction
  (which tool to use for which job) and a design choice given with its
  reason also pass. Off by default because reference documentation states
  limits as negatives on purpose.
- New sentence rule `name-the-thing` (`info`, `low`, off by default): referring to a
  thing by anything other than its name when a name is available --
  a position (the latter, the second one), a stand-in noun or figure (the
  engine for a named service), an allusion to a divide it never names, or
  the document pointing at itself ("this entire writeup"). A position that
  is the thing's own name (step 4, the second retry, Q3), a which-clause
  about named things, and a pronoun pointing at something just named pass.
- New sentence rule `device-before-claim` (`info`, `medium`): a sentence
  that makes its claim through a device -- a mirror or matched pair, a
  riddle, a held-back answer, a singled-out position in a list, a coined
  figure, or a maxim -- instead of stating it plainly. Detection only; the
  calling model decides whether the device earns its keep.
- New sentence rule `maxim` (`info`, `medium`): a sentence that states a
  general saying in place of the fact the case needs, often as a
  paragraph's closing line.
- New sentence rule `dressed-pair` (`info`, `low`, off by default): one
  fact said as if it were two -- a second clause that echoes the first
  clause's verb, or a "both" / "those two things" summing up an earlier
  pair and handed a verdict. It catches pairs that `matched-shape` and
  `name-the-thing` miss.
- New sentence rule `mirrored-opposites` (`info`, `low`, off by default):
  opposite words joining two separate claims so they read as a contrast
  ("identical everywhere it runs and documented nowhere"). Opposites that
  compare one thing across two cases ("runs in staging and never in
  production") pass. The narrow case of `matched-shape`.
- `no-news` also flags a sentence that tells the reader, in the second
  person, about their own past actions or their own past words. A fact is
  not news to the reader who lived it, even when the sentence is specific.
- `names-nothing` judges each sentence with its paragraph. A sentence
  passes when its paragraph makes the claim checkable, and so does a short
  label or verbless fragment that the next sentence spells out. Pointing
  back at things the paragraph named ("these", "this design") does not by
  itself make a new general claim checkable.
- `stock-figure` passes names the writer chose: a command or identifier in
  code, one of a set of options, statuses or modes the paragraph lists, and
  a term the paragraph defines, the defining sentence included. Bold counts
  only when the paragraph sets the phrase up as a name. A stock figure
  elsewhere in the same sentence still flags.
- `unnamed-authority` also flags a claim called known with no source ("a
  known cause", "it is well known that"). A known fact passes when the
  sentence or its paragraph cites a source for it. In an abstract, a result
  the field is said to know is prior work and passes; a person described as
  well known is a reputation, not a claim.
- Graveyard: `stand-in-verb`, a rule for a verb of holding, carrying or
  keeping standing in for a plain verb ("holds the history of a job"), was
  added and reverted. Its only real specimens were two labelled rows, and
  the maintainer ruled that their verbs are worn figures in their own
  trades, not this tell. A version widened to any figurative main verb
  read as ornate prose (`stock-figure`'s job) rather than a stand-in for
  who knows, wrote or decides.
- The default `--register` is now "the reader this document is written
  for", in place of "an engineer on the team reading a design document".
  The model infers the reader from the text, so a run without `--register`
  can flag different sentences than before. Name the reader when you know
  it.
- `script/calibrate run --reader TEXT` asks every register's questions for
  one reader, to measure a candidate default against each register's own
  reader.
- `script/calibrate` retries API errors with backoff, including the
  compare calls, and gains a `blogs` register (HAP-E) alongside RAID's news
  and abstracts. A failed HAP-E download now stops with an error. `script/score-labels`
  is a new script that scores a rule against a synthetic or real label set
  by name.

### [0.1.0] - 2026-09-21

- New sentence rule `unnamed-authority` (`info`, `medium`): a claim handed to
  experts, studies, research, critics or many, an authority the reader could
  not find and that speaks for nobody. Officials, a spokesperson and the
  other sources news quotes by convention pass, and so does an abstract's
  prior work. The reading behind the regex `vague-attribution`.
- New sentence rule `stated-stakes` (`info`, `low`, off by default): a sentence
  that says something is crucial, vital or key and gives no fact, number or
  consequence, in it or in the sentence after it. Off by default because the
  model rarely answers it above low confidence; `--select stated-stakes` or
  `--strict` runs it.
- A rule at `low` confidence (`same-weight`, `matched-shape`) now reports its
  notes when `--select` names it; before, they ran and printed nothing
  without `--strict`. The rule's `low` caps the note's confidence; what a
  default run drops is an answer the model itself gave at low confidence.
- `check --judge` always writes the `{"notes", "judge"}` object, with 0
  requests when no judge rule survived selection. `compare` accepts
  `--drift` after the two files and refuses a third. `status` refuses a key
  with a control character the way `check --judge` does.
- Graveyard: `owned-claim` was retried as `no-actor` and stays out, and
  `buried-verbs`, the paragraph reading of the nominalization shift, joins
  it; neither crossed the flag on any side. The entries in `docs/JUDGE.md`
  say so.
- New paragraph rule `promotional` (`warning`, `medium`): a paragraph in
  which every judgment is favorable, none comes with a measure and no
  drawback appears. The paragraph-level reading behind `puffery-words`,
  which catches the register after the watch words have aged out.
- New paragraph rule `self-narration` (`info`, `medium`): a paragraph whose
  sentences signpost the document, what comes first, what a section covers,
  what the reader should take away, instead of saying something about the
  subject. `throat-clearing` sees the first sentence; this is the paragraph.
- `script/calibrate run` also prints how many units each side would have
  flagged at the confidence `check` reports. A rare flag barely moves the
  rank statistic, so for such a rule the count is the number to quote.
- New paragraph rule `same-weight` (`info`, `low`, off by default): a paragraph
  that states its inferences and opinions as flatly as its measurements, with
  no probably, no we think, and no reason given. Separates model from human
  text in news and abstracts; off by default because a design document argues
  in flat sentences on purpose. `--select same-weight` or `--strict` runs it.
- New sentence rule `trailing-gloss` (`info`, `medium`): a sentence that ends
  on a comma and an -ing clause that interprets the fact before it
  ("highlighting the value of", "underscoring the importance of") rather than
  adding a fact or a consequence. The reading the regex
  `trailing-significance-participle` could not do.
- Graveyard: `redundancy` was retried as `restatement` with the fairness
  reading it was owed, reversed in news against every model side, and stays
  out. The entry in `docs/JUDGE.md` says why.
- `wrap-up` also flags a last sentence that admits problems and then
  promises a bright future ("Despite these challenges, the future looks
  promising"). Its flagged level says so, its message now reads "Paragraph
  ends on a summary, a moral or a hope", and fixtures pin both sides: the
  hope that names nothing is flagged, the same frame closing on a dated
  fact is not. Wikipedia's field guide documents the formula across
  unrelated topics, and the GPT family ends documents on it.

- First release of the judge gem: the rule catalog in `docs/JUDGE.md`, the
  Jev backend, `check`, `compare`, `rules`, `explain`, and `script/calibrate`.
  Requires sloplint 0.9; see "Phase two" in `docs/JUDGE.md` for what is next.
- `check` reports what the judge spent: JSON output is `{"notes", "judge"}`
  with the backend, request count, token counts and cost in dollars under
  `judge`, and the same line goes to stderr. Jev returns no price, so the
  cost is computed from TypeSafe's public price: $42 per billion input
  tokens, output tokens free.
- The key can live in the OS keychain instead of the environment.
  `sloplint-judge key set` stores it once (the keychain tool prompts, so the
  key is never on a command line), the Jev adapter reads it after
  `TYPESAFE_API_KEY`, and `sloplint-judge status` says whether a run could
  happen and where the key is, without reading it. `sloplint-judge key
  unset` removes the item. The check skill probes with `status`.
- `SYSTEMONE_URL` must point at a `typesafe.ai` host, not only be `https`:
  the key and the document go there, so an injected URL on the sanctioned
  command is refused with exit 2.

## sloplint

## [0.12.0] - 2026-12-11

### Changed

- `--strict` is removed, and passing it is a usage error (exit 2) that names
  the replacement. `check --min-confidence low|medium|high` takes its place,
  and the default, `low`, runs the low-confidence rules too. `medium` is the
  old default. `rules` and `explain` no longer mark a rule "off by default".
- `--judge` runs sloplint-judge 0.4.0: a default run now asks the judge's
  sentence rules about every sentence.
- The default-run gate no longer has a five-hit minimum. A rule runs by
  default when its default output is worth reading: most of its flags are
  fair, or it misfires rarely on a tell grating enough that a dismissed
  flag costs less than a miss. A rule let in on the second condition words
  its note as a question.
- The default-run gate in `docs/SPEC.md`, `docs/JUDGE.md` and the README
  now has a minimum: fewer than five hits read in the engineering register
  is too few to decide, and the rule stays as it is. The gate covers the
  judge rules too.
- `negative-subject` now also flags "No" and a common noun as the subject
  of a clause ("No vendor holds a contract."). The frame was cut before
  because people write it too; read in the engineering register, 14 of 21
  hits were fair, so it is back. It needs three more words after the noun
  before the sentence ends, so a fragment or a sign ("No parking on
  Sundays.") is left alone.
- `trailing-significance-participle` now flags ten more verbs: driving,
  representing, reflecting, marking, contributing, illustrating,
  demonstrating, emphasizing, echoing and affirming. They were out because
  people write them too; read in the engineering register, 4 of their 5
  hits were fair.
- `genuinely` stays off by default, for a new reason: it made no hits in
  407,875 words of the engineering register, too few to decide.
- `epistrophe` now runs by default, at `medium` confidence. Read in the
  engineering register, 11 of 20 hits were fair, just over half. Severity
  stays `info`.
- `phrase-echo` stays off by default, for a new reason: read in the
  engineering register, it was judged unreliable there, because technical
  documents repeat a three-word phrase on purpose to name a thing the same
  way again.
- `trailing-restatement` now runs by default, at `medium` confidence and
  `info` severity (was `warning`). This is the maintainer's call, not the
  fair-hit gate (12 of 35 hits were fair): the note is a prompt, and its
  message says when to cut the tail and when to keep it.
- `rule-of-three` now runs by default, at `medium` confidence and `info`
  severity. Its note is a prompt, not a verdict: the reader keeps a triplet
  that names three real things and rewrites one whose third item is there
  for cadence. This is the maintainer's call, not the fair-hit gate.
- Code is never linted. `sloplint check`, with or without `--judge`, now
  blanks fenced code, inline code, HTML comments and URLs on every run, as
  `--markdown` used to. The flag is still accepted and changes nothing.
  `Engine.scan` and `Split.paragraphs` and `Split.headings` now default to
  `markdown: true`, so a library caller and `script/probe-raid` skip code
  too; pass `markdown: false` for the old reading.
  A blanked code block is one long run of spaces, so the nine rules that
  open at a sentence or paragraph start (`cataphoric-teaser`,
  `sit-with-that` and seven more) now open only at the start of such a run;
  `cataphoric-teaser` hung on a large code block before. `thats-the-whole`
  no longer reads the words after a blanked code span as part of "value"
  or "fix" ("That's the whole fix `list` for the release.").

## [0.11.0] - 2026-11-23

### Added

- New rule `x-not-y` (false-correction, `warning`, `medium`): the reversed
  corrective, with the true half first and the rejected half after a comma
  ("That's a gap, not a failure."). `not-x-but-y` and `isnt-x-its-y` only
  see the other order.

### Changed

- `cleanly` (self-rating, `warning`) now flags every use of the adverb, at
  `high` confidence, including the engineering idiom ("applies cleanly",
  "exited cleanly"). Before, it flagged only some frames, and each
  narrowing missed the next frame.

### Fixed

- Under `--markdown`, a line made only of HTML character references, with
  or without tags among them ("&nbsp;", "<br>&#160;"), is dropped. It holds
  no words, so it is not a sentence, and the judge no longer sends it to
  the model. An entity inside running text stays part of its sentence.

## [0.10.0] - 2026-10-13

### Added

- New rule `the-x-is-not-the-x` (cadence, `warning`, `medium`): one head noun on both sides of
  a negated copula, split in two by a clause and never told apart ("the
  one you want is not the one that runs the studio"). The negated twin of
  `the-x-is-the-x`.
- New rule `negative-subject` (cadence, `warning`, `medium`): a negative pronoun (Nothing,
  Nobody, No one, None) standing as the subject of a clause, dressed up
  with a second negative-subject clause joined by "and", or a negated
  relative clause on the object ("nothing gets merged that
  does not get reviewed."). Bare "Nothing happened." and "No one knows."
  are left alone.

### Changed

- Full output (`-o full`) shows each note's confidence next to its
  severity. The `--strict` help, in `sloplint check` and `sloplint-judge check`,
  says it also reports low-confidence notes, and that those are places to
  look, not findings.
- `--register` under `--judge` now defaults to "the reader this document
  is written for" instead of a design-document reader, and its help asks
  you to name the real reader. The check skill passes one.
- `sloplint explain ID` also explains the judge's rules when sloplint-judge
  is installed, so every rule id in a `check --judge` note explains from
  one command. `--help` and the check skill say so.
- Under `--strict`, a run that reports low-confidence notes says on stderr
  how many there are and that they are places to look, not findings.
  stdout is unchanged, so JSON output still parses. The check skill no
  longer adds `--strict` unless asked, and puts a low-confidence note to
  the person as a question instead of editing on it.

### Fixed

- `rule-of-three` no longer flags the last three words of a longer list,
  including a list hard-wrapped onto an indented line. A real triad after
  an introductory comma ("in a word, fast, cheap, and simple") is now
  missed too: a regex cannot tell a list comma from any other comma.
- `negative-subject`'s frames now accept a clause break (a comma before a
  coordinating conjunction, or a bare comma, semicolon or colon) as well
  as the end of the sentence, so a real clause followed by more of the
  same sentence still matches; and its relative-clause tail now allows one
  to ten words instead of at most three, so a real "that does not X" tail
  isn't cut short.

## [0.9.0] - 2026-09-21

### Added

- `sloplint check --judge` runs the rules of sloplint-judge alongside the
  regex catalog and merges the notes in document order. The judge is a second
  gem built from this repository (`sloplint-judge.gemspec`, `exe/sloplint-judge`)
  whose rules are questions put to a System One model. sloplint loads it by
  name only and exits 2 with an install hint when it is missing. A backend
  failure under `--judge` is exit 3 and writes no notes. See `docs/JUDGE.md`.
- `Sloplint::Split`, a paragraph and sentence splitter that keeps offsets into
  the source, and `Engine.context_window`, the note's context drawn for any
  span rather than only a regex match. Both are used by the judge.
- `script/calibrate`, which measures a judge backend against RAID and a
  current-model side generated from RAID's own prompts, and reports the
  pass lines from `docs/JUDGE.md`.

### Fixed

- `--markdown` opens and closes a fenced code block only at the start of a
  line, at any indent, so a fence under `10. ` or a nested bullet still
  pairs. A fence quoted inside a sentence (```` ``` ````) used to open a
  block there, and every fence after it paired wrong for the rest of the file.
- The splitter also drops indented code blocks (four spaces or a tab), lines
  that are one HTML tag, and YAML front matter under `--markdown`, so none of
  them reach the judge as prose.

## [0.8.1] - 2026-09-20

### Added

- `cataphoric-teaser` (self-rating, warning, high confidence): the
  forward-pointing tease that sells a claim as rare knowledge before making
  it. "Here's what nobody tells you about hiring.", "The part most people get
  wrong is the rollback." Three closed frames (a forward demonstrative, a
  noun slot, a scarcity subject and a verb of telling); the bare-subject
  form must reach a copula or colon, and "that's what nobody understands"
  points backward and is left alone.
- `punch-sentence` (cadence, info, medium confidence): the verbless beat of
  one to three words wedged between two long sentences in the middle of a
  paragraph, "Not anymore." and "Simple.", which `mic-drop-closer` and
  `bare-auxiliary-closer` only see at a paragraph's end. Two closed shapes:
  a negator with up to two words after it, or one capitalised word of five
  letters or more. Titles, initials and case citations before the stop are
  guarded, and short clauses with a subject ("He agrees.") are not matched.

## [0.8.0] - 2026-09-15

### Changed (breaking)

- The four old categories are gone: `rhetorical-tic`, `structure`, `puffery`
  and `hedging`. Nine new categories replace them, each named for the move
  the construct makes: `self-rating` (the writer grades their own prose or
  claim), `closer` (closes by restating or announcing the point), `cadence`
  (rhythm: repetition, parallelism, the long-then-short kicker), `puffery`
  (inflates the subject), `false-correction` (corrects a reading nobody
  offered), `false-concession` (performs balance or candor and gives nothing
  up), `reader-address` (instructs or flatters the reader),
  `borrowed-metaphor` (an engineering term applied to an argument), and
  `punctuation` (the mark itself). Every note, `--select`, and `--ignore` now
  use these nine names; the four old names are gone, not aliased, so a
  script still passing one gets a usage error instead of a silent no-op.
- The rule `ellipsis-closer` is renamed `bare-auxiliary-closer`. Nothing
  about its pattern, message, or fixtures changed, only the id.
- `severity` now rates only what the construct costs the prose (`error`,
  `warning`, `info`). A new field, `confidence`, rates how likely a match is
  a false positive (`high`, `medium`, `low`), and a `low` rule replaces what
  used to be `default_on: false` — it stays out of a normal run and needs
  `--strict` or its own id named directly to turn on.
- `sloplint rules --json` drops the `default_on` field and adds `confidence`
  and `rationale` for every rule. Each note in `check` output also gains a
  `confidence` field alongside `severity`.
- `--select <category>` no longer turns on that category's low-confidence
  rules. Naming a category now selects only its default-on rules; to run a
  low-confidence rule, pass `--strict` or name the rule's own id.
- Every rule's severity was re-rated for what the construct costs the prose,
  now that confidence carries the false-positive question on its own. The
  catalog reads 11 `error`, 56 `warning`, 13 `info`. Nothing shipped at
  `error` before: the eleven that do now are the ones that hurt a sentence in
  any register, the puffery family (`puffery-words`, `rich-tapestry`,
  `vital-role`, `impact-noun-vague`,
  `trailing-significance-participle`), the tautology and self-ranking moves
  (`the-x-is-the-x`, `cleanest-x`, `most-honest-x`), the fake balance
  (`two-things-true`, `none-of-this-is-to-say`) and `vague-attribution`.
  Twenty rules moved from `info` to `warning`, among them `em-dash-overuse`:
  one em dash is a style choice, three in a paragraph is the tell, so the
  dense form now costs more than `em-dash`. Any tool that keys off severity
  sees different values for the same text.

### Fixed

- The test suite failed with no locale set, because `spec/plugin_spec.rb`
  read files without forcing UTF-8. Fixed to read as UTF-8 regardless of the
  environment's locale.
- The README and SPEC quoted an outdated rationale for `no-x-no-y` and an
  outdated sample of `sloplint check` output. Both are corrected and now
  pinned by tests, so a future drift between the docs and the code fails the
  build instead of sitting unnoticed.
- SPEC's description of the `Rule` model and of the package's file layout
  had fallen out of step with the code. Both are corrected to match.
- `--help` was missing `count` from its list of note keys, even though a
  note already includes it for rules that tally items. Added.

### Added

- A test asserting that no rule id ever matches a category name, since
  `--select` and `--ignore` resolve a name against both and a collision
  would make one shadow the other.

## [0.7.0] - 2026-09-15

### Added

- `--strict` runs the full catalog, including the five rules that ship off
  by default. Before this, the only way to turn one on was to name it in
  `--select`, which also turned off every other rule unless you listed
  those too. `--ignore` still subtracts on top of `--strict`, and
  `--select` is unchanged.
- `ellipsis-closer` (structure, info) flags the long-sentence-then-short-closer
  kicker `mic-drop-closer` catches, but built on the opposite verb shape: the
  closer's verb phrase is elided down to a bare auxiliary with no object,
  "The agent did." rather than a quantifier plus a full verb. No subject list
  is needed — the tell is the missing verb, not the subject — so "That",
  "This" and "It" are not excluded the way `mic-drop-closer` excludes them.
  A negative lookahead drops a closer that still holds a wh-word, since that
  marks a subordinate clause with its own complement rather than an elided
  one. Reuses `mic-drop-closer`'s long-sentence prefix.
- `actually-not-x`: the adverb and a trailing "…, not X" in one clause, as in
  "The disclosure actually covered two incidents, not one". Either marker
  alone is ordinary technical English and neither is matched on its own; the
  tell is the two of them doubled up, correcting an alternative the reader was
  never offered. The narrowing is structural, not a word list: the comma in
  front of "not" has to be the first comma of its clause and has to follow a
  word, so a fronted setup ("Despite the name, …") and a parenthetical both
  drop it. Nothing crosses a line break, so two rows of a table cannot weld
  into one correction.
- `real-x-real-y` (rhetorical-tic, info) flags the same "real" used twice
  attributively in one sentence, in front of two different nouns: "it can
  trigger real API calls or hold real credentials". Bare "real" is an
  ordinary word, so the narrowing is the repetition itself, not a noun
  list. A hyphen on either side takes it out ("real-time", "non-real"), a
  backreference requires the second noun to differ from the first, and a
  short closed list drops the fixed senses of this register (real time,
  real-world, real numbers, real user monitoring, real estate, real money).
- `phrase-echo` (rhetorical-tic, info, off by default) flags a three-word
  phrase that comes back within a few hundred words, the model reusing a
  phrase it has just minted. Each word must be four characters or more and
  lowercase-led, and one of them six letters with nothing but letters, so "in
  order to", "couldn't have been" and "New York City" never match. The window
  does not cross into a list item or a table row. Off by default: a term of
  art repeats because it must, and in reference prose the pattern fires on
  names by the thousand per million words.
- `trailing-restatement` (structure, info, off by default) flags the tail
  that says the sentence again in other words: ", which means …", ", which
  is to say …", ", meaning …", and four participles that hang a result off
  the sentence (", making it easier", ", allowing us to", ", giving them
  more", ", leaving you with"). The connective is all a pattern can see, and the
  same connective states a real consequence in careful prose, so the rule
  runs only when selected.

### Fixed

- `check`'s options now work without the command word: `sloplint --markdown -`
  and `sloplint --strict -` scan, as the README has said `sloplint -` does.
  Before, the global parser rejected any option it did not own with
  `invalid option`, so `check` had to be spelled out whenever an option
  came first. An option no command knows still exits 2.
- `--markdown` now blanks `<!-- -->` comment blocks along with fenced code,
  inline code and URLs. Planning notes kept in comments never render, so
  every rule that fired inside one was a permanent false positive.
- `rule-of-three`'s message, rationale, README and SPEC entries said it
  flagged three parallel comma items. The pattern requires single words in
  the closing two slots, so a triad of phrases never matched; the text now
  says that.

## [0.6.0] - 2026-09-08

The catalog grows from 50 rules to 75, and sloplint ships as a Claude Code
plugin as well as a gem.

### Added

- sloplint now ships as a Claude Code plugin as well as a gem. Add the
  marketplace `benjaminjackson/sloplint` and install `sloplint`; the plugin
  carries the Ruby source with it, so nothing is installed from a package
  index and it works where `gem install` cannot reach the network — Claude
  Cowork above all. The plugin adds one skill, `/sloplint:check`, which runs
  the scanner and reports what it returns. The skill refuses to assess prose
  on its own when the scanner cannot run, because a review with no scan
  behind it reads exactly like one with a scan behind it.
- `not-by-x-but-by-y`: the corrective frame on a repeated preposition, "not
  by luck, but by design". The copula rules cannot see it because nothing
  anchors "not" but a verb or a dash, so the anchor is the preposition, which
  must repeat after "but". Ships at `info`: Thoreau and Melville write it too.

### Fixed

- `check` now reads files and stdin as UTF-8 whatever the locale says. A
  sandbox with no `LANG` set — Claude Cowork's, among others — leaves Ruby's
  default external encoding at US-ASCII, and the first em dash in a draft then
  failed the whole scan with `invalid input: invalid byte sequence in
  US-ASCII`. Prose is the only input sloplint takes, so UTF-8 is the
  assumption rather than the locale's guess. Genuinely invalid UTF-8 is still
  exit 2.

### Changed

- `thats-the-whole` now takes `value` and `fix` after "that's the whole",
  alongside `point`, `game`, `thing`, `deal` and `story`. The contracted
  closer is the one an agent writes in technical prose ("That's the whole
  value of the `info` tier", "That's the whole fix"), and `is-the-whole-x`
  sees only the uncontracted "is", so the sentence slipped both rules. The
  uncontracted "That is the whole fix." moves with it, from `info` under
  `is-the-whole-x` to `warning`. The two new nouns must end the sentence or
  the paragraph, or run into one of the words a closer trails off on, so
  `thats-the-whole` leaves "value chain", "value-add" and "fix list" alone
  however the line wraps (`is-the-whole-x` still reads the uncontracted
  "That is the whole value chain" at `info`, as it did), and a curly
  apostrophe now counts as a contraction. Both rules interpolate one `WHOLE_CLOSERS`
  fragment, so the lists cannot drift, and a spec walks every noun through
  every form the two wrappers treat differently. Neither noun appears after
  "that's the whole" in 1.55M words of public-domain prose.

- Empty or whitespace-only input
 is now exit 2 with `empty input: nothing to
  check in ...`, instead of exit 0. Reporting a scan of nothing as a clean
  scan is the same trap a mistyped rule id sets, and gets the same answer. The
  text is tested before `--markdown` blanks code and URLs, so a file holding
  only a fenced code block still exits 0; and only an all-empty set of sources
  is an error, so one empty file among several named ones is left alone.

- The executable moved from `bin/sloplint` to `exe/sloplint`. claude.ai
  rejects a plugin with a top-level `bin/` directory, which would block
  organization distribution. `gem install sloplint` is unaffected.

- `exe/sloplint` now checks `RUBY_VERSION` before loading anything and aborts
  with an explanation, rather than raising `NoMethodError` from `Data.define`.
  The Ruby macOS ships at `/usr/bin/ruby` is 2.6 and hits this.

### New rules

- `from-x-to-y-chain` (rhetorical-tic, warning) flags two or more
  comma-separated "from X to Y" spans in a row: "from guessing to measuring,
  from hoping to knowing". Each span names two poles and nothing between
  them, and stacking them sweeps across a change without describing it. Two
  human shapes are skipped: the relay, where each span starts where the last
  ended ("from the egg to the worm, from the worm to the fly"), and the
  reduplication, where a span has the same word at both ends ("from hummock
  to hummock"). Operands must open with a letter, so a list of ranges ("from
  1990 to 1995, from 1997 to 2001") is not a chain. With those out it flags once in 2.4M words of pre-2022
  Hacker News (a geographic sweep) and once in 1.25M words of public-domain
  prose (Joyce).

- `one-x-one-y` (rhetorical-tic, warning) flags three or more "one X" items
  in a comma chain that stands on its own: "One owner, one repository, one
  weekly prune." The word does no counting; it sets a rhythm. The chain must
  open a sentence or follow a colon, because after a verb ("the flat has one
  bedroom, one bathroom, one balcony") the word is counting. Items are
  letter-led, so an enumeration over numbers is out; the distributive "one
  for you, one for me, one for the pot" is skipped at any length. Nothing in
  2.4M words of pre-2022 Hacker News or 1.25M words of public-domain prose.

- `everyone-nobody` (structure, warning) flags the comma-spliced antithesis
  on quantifier subjects: "Everyone wants the dashboard, nobody maintains
  it." The
  balance is what makes the diagnosis sound settled. The comma splice is
  required (with "and" it is a sentence, with a period it is two), the two
  subjects must differ in polarity, and the second clause must close the
  sentence. Nothing in 2.4M words of pre-2022 Hacker News or 1.25M words of
  public-domain prose.

- `and-what-it-should` (rhetorical-tic, warning) flags the elliptical tail:
  "List what the assistant knows about the client, and what it should." The
  second clause borrows its verb from the first and closes on a bare modal
  or a negated auxiliary, so the sentence ends on a contrast it never
  states. The comma, the conjunction, and the full stop right after the
  modal are all required; the affirmative copula and do-verb ("and what he
  does.") are complete clauses and stay out, and so does a question.
  Nothing in 2.4M words of pre-2022 Hacker News or 1.25M words of
  public-domain prose.

- `abstract-lives-in` (rhetorical-tic, info) flags an abstraction given an
  address: "the craft that lives between the two desks", "its context lives
  in a folder nobody else can open", "the value sits in the follow-up". The
  subject list is closed and abstract, so people and dogs living and sitting
  places never match, and a capitalised subject is a proper noun. "with" is
  left out of the prepositions because "the decision sits with the board" is
  ordinary English for who is responsible, "at" because "the value sits at
  ten million" is a quantity, and "lies in" because "the problem lies in
  the assumption" is where a fault is. It ships at info because the same
  shape says where information literally is ("the knowledge lives in our
  heads"), and a sample of pre-2022 Hacker News biased toward the
  construction turns up a few of those per million words, all human. A
  draft that keeps giving ideas addresses should be read as a warning.

- `np-fragment-and` (structure, info) flags a whole sentence made of two
  noun phrases and an "and": "A named owner and a quarterly review." It is
  the fix half of a model's problem-then-fix pair with the verb left out,
  and its usual habitat is a bulleted list, so a list marker may open it.
  Each phrase is one to three words, and no auxiliary or modal may appear,
  contractions included. It ships at info because a lexical verb is
  invisible to the pattern: "A car and a truck collided." has the same
  shape and flags. That sentence is rare in the corpora (nothing in 2.4M
  words of pre-2022 Hacker News, once in 1.25M words of public-domain
  prose), but it is a sentence, so one flag is a question; a draft full of
  them should be read as a warning.

- `the-x-is-the-x` (rhetorical-tic, warning) flags the repeated-head
  equative: "the reason it holds up is the reason the other half happens",
  "the problem with the tool is the problem with the team". A backreference
  catches the same abstract head noun on both sides of the copula, so the
  sentence equates two things while naming neither. The head list holds
  only nouns that cannot name an object, since "the key to the front door
  is the key on the red fob" is an identity statement; the two heads must
  share a clause, so an earlier "the cost was low, but shipping is the
  cost" never pairs; and the second head must be followed by a preposition,
  determiner, quantifier, pronoun, plural noun or punctuation, so "the
  answer key" is not a repeat. Once in 2.4M words of pre-2022 Hacker News;
  nothing in 1.25M words of public-domain prose.

- `same-determiner-chain` (rhetorical-tic, info) is the quiet cousin of
  `one-x-one-y`: three or more comma-separated items opening on the same
  determiner or quantifier, "every file, every branch, every deploy", caught
  with a backreference. The narrative possessives (my, his, her, their, its)
  are left out, since "his fame, his position, his life" is every
  novelist's. It ships at info because the device is one humans use on
  purpose: about 8 per million words of pre-2022 Hacker News and 14 per
  million
  in public-domain prose. One is a question; several in a draft should be
  read as a warning.

- `quip-question` (structure, info) flags the verbless question that opens
  a pitch: "No invite?", "New to the tool?", "Still stuck?". It must start a
  sentence, open on one of a short list of words, and close on the question
  mark within four more words with no auxiliary or contraction, so a real
  question stays out; "Need" and "Want" are left off the list because "Need
  help?" is a question with its verb elided. Ships at info: about six per
  million words of pre-2022 Hacker News, all of them replies asking the
  same shape of a person; nothing in public-domain prose outside Joyce's
  dialogue. Several in a draft should be read as a warning.

- `is-the-whole-x` (rhetorical-tic, info) is `thats-the-whole` on any
  subject: "That periodicity is the whole tell.", "Consistency is the real
  test." It yields only the exact sentences the two older rules own
  ("that/this is the whole point/game/thing/deal/story" and "is the entire
  point/game/thing/deal/story"), so nothing is reported twice and "This is
  the real test." is not lost. An interrogative subject is out, since a
  question is not a closer; "only", "deal", "thing" and "cost" are left out
  because "is the only thing", "the real deal", "the real thing" and "the
  whole cost" are ordinary speech. Ships at info: about three per million words of
  pre-2022 Hacker News, nothing in public-domain prose. Several in a draft
  should be read as a warning.

- `bare-equative` (rhetorical-tic, info) flags a sentence that opens on an
  abstract head noun and equates it with a definite noun phrase: "The tell
  here is the periodicity.", "The lesson is the handoff." The head list is
  the one `the-x-is-the-x` uses, so "The key is the brass thing on the hook"
  is a definition and stays out; the copula (including "isn't") must be
  followed by "the" and a lowercase word, so "The problem is real", "The
  answer is a mess", "the same", "the first" and "the Slack thread" are all
  out; a list marker may open it. Ships at info: about four per million
  words of pre-2022 Hacker News, nothing in public-domain prose. Several in
  a draft should be read as a warning.

- `mic-drop-closer` (structure, info) flags the kicker: a sentence of sixty
  or more characters, then a two-to-eight-word closer that ends the
  paragraph and opens on a quantifier or deictic, "Nothing here needs a new
  login.", "Most teams end up with two." A blank line or the end of the
  text must follow the closer, so a bullet followed by another bullet is
  not one; both sentences may be hard-wrapped; and whitespace runs in the
  long sentence are capped, so a URL blanked by `--markdown` cannot make it.
  Ships at info because people end paragraphs this way too, at about 150
  per million words of pre-2022 Hacker News (a comment ends on a verdict);
  one flag means nothing. A draft where it repeats paragraph after
  paragraph is the tell, and the rationale tells the agent to read that as
  a warning.

- `short-run` (structure, info) flags three consecutive sentences of thirty
  characters or fewer, each closing on a full stop with no quotation mark:
  "Nobody used it. A named owner. Then a review." The run must start at a
  real sentence boundary, so the short tail of a hard-wrapped sentence never
  opens one; dialogue is out by the boundary, sentences with digits as data,
  initials and abbreviations as not sentence ends, consecutive bullets as a
  list, and questions and exclamations by design. Ships at info: a staccato
  run is a device people use on purpose, at about thirty per million words
  of pre-2022 Hacker News. A draft that keeps doing it is the tell, and the
  rationale tells the agent to read that as a warning.

- `epistrophe` (rhetorical-tic, info, off by default) flags two clauses
  that end on the same two-word phrase, the second closing the sentence:
  "built for one desk, and almost no job is done at one desk." Two
  backreferences catch the repeat, so the phrase may be hard-wrapped; an
  article-led phrase, a short second word, a long or punctuated second
  clause, and a clause made of blanked Markdown are all out. It is off by
  default like `rule-of-three`: the figure is one Emerson and Marcus
  Aurelius use on purpose, and on pre-2022 Hacker News most of the 42 hits
  per million words are plain phrase reuse. Select it when a draft is
  suspected of leaning on it; several then should be read as a warning.

- `intersection-of` (rhetorical-tic, warning) flags "the intersection of X and
  Y" used as positioning: a writer placed between two fields, saying nothing
  about either. "at" is not required, so "explores the intersection of art and
  technology" flags the same as "sits at the intersection of". Two guards keep
  the literal senses out. A street corner names capitalised streets ("Elm",
  "Broadway", "Highway 12"), so the word after "of" must be lowercase or an
  all-caps acronym; "AI", "UX" and "HCI" are the metaphor's usual operands and
  no street is spelled that way. Geometry and set arithmetic name their operands,
  so a literal noun ("curves", "lines", "arrays", "ranges", "roads") within two
  words of "of" drops the note.

- `and-nothing-else` (rhetorical-tic, warning) flags a sentence that closes on
  ", and nothing else", ", nothing more", ", nothing further" or ", and no
  more". A model told to return one thing and nothing else carries the phrasing
  into the prose it writes afterwards, where the exclusion repeats what the
  sentence already said.
- `nothing-else-frag` (rhetorical-tic, warning) flags the same exclusion built
  as a fragment: "Return the JSON. Nothing else."
- `honestly`, `honest-x` and `most-honest-x` (rhetorical-tic, warning) answer
  the "honest" habit the way `cleanly`, `clean-x` and `cleanest-x` answer the
  "clean" one. `honestly` takes the manner adverb closing on a full stop or
  comma ("these two rows compare honestly"); `honest-x` takes the adjective in
  front of the writer's own construction ("an honest comparison", "the honest
  framing"); `most-honest-x` takes the self-ranking superlative.

  `honestly` is anchored on position alone, so a dialogue tag ("said Isabel
  honestly") and the sentence-final hedge of casual speech ("it's beyond boring
  honestly") both match. Both are rare: twice in 3.65M words of public-domain
  prose and ten times in 6.07M words of pre-2022 Hacker News. The two noun
  rules flag nothing in either corpus; "an honest answer" and "an honest
  assessment" are left out because on Hacker News they mean a person telling
  the truth, not a writer praising their own framing.

  Both rules are wide on purpose. There is no verb list and no imperative
  requirement, so the only narrowing is structural, and English has always used
  this tail: the pair flags three times in 1.92M words of public-domain prose
  and twice in 461k words of pre-2022 Hacker News, and `and-nothing-else` flags
  every refrain in "The Raven". Expect to dismiss it on fiction and on quoted
  verse.

## [0.5.0] - 2026-08-27

The catalog grows from 49 rules to 50, and `check` becomes the default
command.

### Changed

- A first argument that is not a command name is now taken as a path, so
  `sloplint draft.md` and `sloplint -` scan instead of failing with
  `unknown command`. A mistyped command fails as a missing file, still exit 2.

### New rules

- `trailing-significance-participle` (`structure`, `warning`): the participle
  clause hung off the end of a sentence to say what a fact means, "the sign
  carries both names, showcasing the range of travellers it draws". An event
  cannot showcase anything, so the claim belongs to a narrator who never
  appears in the text.

  The verb list is closed and narrow: `highlighting`, `showcasing`,
  `reinforcing`, `shaping`, `enhancing`, `cementing`, `solidifying`,
  `embodying`, `fostering`, `facilitating`, `signalling`. Verbs humans write
  in the same position -- `driving`, `representing`, `reflecting`, `marking`,
  `contributing`, `illustrating`, `demonstrating`, `emphasising`, `echoing`,
  `affirming` -- stay out, because they usually take a person as the subject
  and a regex cannot see the subject. `underscoring` is left to
  `underscores-highlights`.

  Two guards drop gerund lists: a preceding -ing word means the match is a
  middle list item, and a following comma, "and" or "or" means it is not the
  last item. "signalling to" is the physical gesture and does not flag.

## [0.4.0] - 2026-08-26

The catalog grows from 29 rules to 49. Every new rule was probed against
pre-2022 Hacker News comments or Project Gutenberg texts before shipping,
and each narrowing is pinned by an `examples_ok` fixture.

### New rules

- `worth-saying-plainly` (`rhetorical-tic`, `warning`): the self-rating
  opener, "Worth saying plainly, ...". Needs all three slots -- evaluative
  adjective, speech verb, manner adverb -- at a sentence or paragraph start.
- `hold-onto-that` (`rhetorical-tic`, `warning`): the sentence-initial
  reader directive "Hold onto that" / "Hold on to this".
- `cleanly` (`rhetorical-tic`, `warning`): the bare manner adverb, "splits
  cleanly into", "maps cleanly onto".
- `clean-count` (`rhetorical-tic`, `warning`): a number plus "clean" plus a
  partition noun, "two clean buckets".
- `cleanest-x` (`rhetorical-tic`, `warning`): the superlative used to rank
  one's own claim, "the cleanest framing is".
- `clean-x` (`rhetorical-tic`, `info`): "clean" in front of an idea as
  praise, "a clean abstraction".
- `earns-its-place` (`rhetorical-tic`, `warning`): "earns its place" and
  "earns its keep", the metaphor of a sentence or feature paying rent.
- `does-a-lot-of-work` (`rhetorical-tic`, `warning`): the remark that points
  at a word and rates its load, "that qualifier does a lot of work here".
- `failure-mode-here` (`rhetorical-tic`, `warning`): "the failure mode here
  is", the engineering term borrowed for an argument or a person. The
  deictic "here" is the whole narrowing.
- `thats-the-tension` (`rhetorical-tic`, `warning`): the sentence-initial
  closer "That's the tension." and "That's the bet:".
- `right-up-until` (`rhetorical-tic`, `warning`): "right up until it
  doesn't". The intensifier is the narrowing -- the plain "until it doesn't"
  is an old human idiom and stays clean.
- `two-things-true` (`rhetorical-tic`, `warning`): "two things can be true",
  the concession that names neither half.
- `notice-what-there` (`rhetorical-tic`, `warning`): the self-referential
  attention cue, "Notice what that argument did there", "Read that again".
- `notice-what` (`rhetorical-tic`, `info`): the bare sentence-initial
  "Notice what ...", the quiet half of the pair above.
- `none-of-this-is-to-say` (`rhetorical-tic`, `warning`): the sweeping
  concession that retracts an argument nobody made.
- `if-im-being-honest` (`rhetorical-tic`, `info`): the candor preamble.
  Plain "to be honest" and "I'll be honest" stay clean.
- `genuinely` (`rhetorical-tic`, `info`, off by default): every
  "genuinely". No allowlist separates the intensifier from the contrastive
  use, so the rule runs only when named in `--select`, beside
  `rule-of-three`.
- `question-isnt` (`structure`, `info`): the corrective frame in
  interrogative dress, "The question isn't whether X, it's whether Y".
  Requires the resolving clause.
- `and-thats-fine` (`rhetorical-tic`, `info`): the permission-granting
  closer. The match must open and close a sentence.
- `less-about-more-about` (`structure`, `info`): the comparative
  reframe, "It's less about X and more about Y". Both halves required.

### Changed rules

- `sit-with-that` broadened to any object. Two branches: the deictic object
  needs no anchor, any other object needs the sentence-initial imperative.
- `the-punchline-is` widened to take "the honest answer is" and "the honest
  version is".
- `worth-naming` and `worth-saying-plainly` widened together and stopped
  double-flagging. Both take more verbs; `worth-naming` now yields the
  adverb-bearing form to `worth-saying-plainly`.

### Docs

- `docs/SPEC.md` credits Wikipedia's "Signs of AI writing" and slopwash.com's
  anti-slop ruleset, next to proselint, vale and write-good.
- The SPEC rule catalog had drifted ten rules behind the code. It is resynced,
  and `spec/rules_spec.rb` now asserts every rule id appears in `docs/SPEC.md`,
  the same way it already asserts the README counts.

## [0.3.0] - 2026-08-02

- New rule `load-bearing` (`rhetorical-tic`, `warning`): "load-bearing" used
  as a borrowed metaphor for anything important, outside its literal
  construction sense (a wall, a column, a beam). Guards on both sides —
  a building noun right after it, or the predicate form ("the wall is
  load-bearing") — leave the construction sense clean.
- New rule `is-is` (`rhetorical-tic`, `warning`): the doubled copula, "what it
  is is a mistake" / "the thing is, is that...". No anchor needed -- the bare
  pattern scored 0 hits across ~1.9M words of public-domain and modern prose.
- `exactly-the` replaced by the broader `exact-exactly` (`rhetorical-tic`,
  now `info`): flags "exact/exactly" generally, not just the fixed "exactly
  the point/kind/problem/…" phrase shape, with an allowlist for the places
  it's doing real work (numbers, times, same/opposite/way/etc.). Severity
  drops to `info` because a common word will still slip through on cases
  the allowlist hasn't seen yet.
- `thats-not-nothing` replaced by the broader `not-nothing`
  (`rhetorical-tic`, `warning`): catches the "is not nothing" litotes
  regardless of subject ("Fifty basis points is not nothing"), not only
  the demonstrative-subject form ("that's not nothing"). Personal-subject
  litotes ("he was not nothing to her") and the "there is not nothing"
  philosophy frame are allowlisted as legitimate human use.
- `underscores-highlights` broadened (`puffery`, still `info`): "underscores
  the need for", "underscored how fragile", and "underscoring the urgency"
  now match, not only the fixed "underscores/highlights/emphasizes its/the/
  their importance/significance" phrase. The character-noun sense
  ("a leading underscore", snake_case) stays excluded.

## [0.2.0] - 2026-07-28

- `is-real-and-not` and `worth-naming` move from `warning` to `info`. Both
  patterns match on surface form alone and can't tell the AI cadence from an
  unrelated sentence that happens to share it: "is real, and/but/not" fires on
  any predicate-adjective sentence regardless of what follows the conjunction
  ("my debt to my senses is real and constant" -- Emerson), and "worth naming"
  collapses the AI meta-signpost with the plain sense of a thing worth
  mentioning ("the only thing worth naming to do that" -- Emerson). Probed
  against a 1.06M-word corpus (Austen, Melville, Madison, Thoreau, Emerson);
  the other 19 rules still at `warning` were probed too and held up clean.
- `puffery-words`' bare `nestled` matched the literal verb as often as the
  puffery sense -- a head nestled against a shoulder, a kitten nestled into a
  blanket. It now requires a following in/among/between, the shape the
  travel-brochure cliché actually takes ("nestled in the hills").
- New rule `not-x-but-y` (`structure`, `info`): the bare corrective "is not A
  but B" with no escalation word, comma before "but" or none. Ships at `info`
  because the line between a corrective and an ordinary concession is
  syntactic, and a pattern can only approximate it — a concession with an
  elided subject ("was not perfect but got us there") still gets through.
- New rule `no-x-no-y-frag` (`rhetorical-tic`, `info`): the "no X, no Y"
  cadence built from sentence fragments ("No fluff. No filler.") rather than
  commas. `info`, not `warning`, because two short "no" sentences in a row is
  also just writing.
- `not-just-x-but-y` now also catches "not because A, but because B" and the
  escalation words `merely`, `simply`, and `solely` alongside `just`/`only`.
  It keeps `warning`: the escalation word is a deliberate authorial move.
- Both `not-…-but-…` rules now stop at a paragraph break, so an unpunctuated
  heading or list item no longer joins up with the next paragraph's "But …".
- `no-x-no-y-frag` links must begin a sentence, so an ordinary sentence can no
  longer donate its tail to a chain ("There was no bread. No milk either." is
  one sentence and one fragment, not a chain), and the link separator is
  capped at two spaces so a code span blanked by `--markdown` cannot weld two
  distant fragments together.
- `sloplint explain` no longer breaks its aligned fixture block when a fixture
  contains a newline; those are escaped as `\n`.
- Notes carry a new `context` field: the match bracketed inside ~40 characters
  of surrounding prose. Human output shows it in place of the bare match, which
  told you nothing when the match was a single word or a lone em dash. `excerpt`
  is unchanged and still the bare match.
- New rule `em-dash` (`structure`, `info`): flags every em dash, not just
  paragraphs dense with them.
- `em-dash-overuse` (3+ em dashes in one paragraph) is now `warning`, up from
  `info`.

## [0.1.0] - 2026-07-24

First public release.

- 24-rule catalog across four categories: rhetorical-tic, puffery, structure,
  hedging. See `sloplint rules` or `README.md` for the full list.
- `check`, `rules`, `explain`, `version` commands; JSON and human-readable
  output; `--select`/`--ignore` by rule id or category; `--markdown` to skip
  fenced code, inline code, and URLs before scanning.
- Exit codes: `0` clean, `1` notes found, `2` bad arguments or invalid input
  (including invalid UTF-8 and unknown `--select`/`--ignore` ids).
- Zero runtime dependencies; requires Ruby >= 3.3.
- `-v`/`--version` print the version and exit 0. optparse auto-registers its
  own `--version` switch on any parser that doesn't define one, and that
  default printed "version unknown" to the real stdout and hard-exited,
  bypassing the `out:`/return-a-code contract every other path honors --
  caught by hand-testing the freshly built gem before this release shipped.
- Rationale text (`sloplint explain`) across six rules no longer narrates the
  rule's own implementation -- pattern scoping, anchoring, tuning history,
  corpus-driven thresholds. It states why the construct reads as AI writing
  and nothing else.

Rules narrowed against a corpus of real human prose (the Federalist Papers,
Moby-Dick, Walden) before release:

- `not-just-x-but-y` anchored on a preceding copula so it no longer flags
  ordinary correlative conjunctions ("not only... but...").
- `puffery-words` dropped the bare adjective "profound" and narrowed "in the
  heart of" to require a place object, both unguarded false-positive sources.
- `em-dash-overuse`, `thats-how-x`, and `announced-takeaway` scoped to real
  paragraphs (blank-line boundaries) instead of source lines, so hit counts
  no longer swing on Markdown line-wrapping.
- `clause-triad-then` removed: went 0-for-40 on its own description against
  the human corpus, and no reliable narrowing was found.
- `no-x-no-y`'s rationale corrected to match what the pattern actually does
  (fires at two items; the frequency gap between human and model prose is
  the justification, not an item-count claim the pattern didn't enforce).

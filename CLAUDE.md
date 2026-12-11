# sloplint

Rules are data, not code — `Rule.new` entries in `lib/sloplint/rules.rb`. The
engine never grows a branch for a rule; if a tell needs logic, that's a signal
the regex is wrong, not that the engine needs a feature.

## Docs mirror the catalog

`docs/SPEC.md` lists every rule by id, and nothing regenerates it, so adding
or removing a rule stales it. `spec/rules_spec.rb` asserts every id in `RULES`
appears in the SPEC, so update it in the same commit. The README does not
quote rule counts, on purpose: a number restated in prose is a maintenance
cost with no reader who needs it. Keep it that way. Any other doc that
restates what's in the catalog by name still has to move with it.

## New rules ship narrowed

Every rule needs `examples_bad` and `examples_ok`; the spec runs them as
fixtures. Before shipping one, probe the pattern against ordinary human prose
and find the false positives — they're always there. Then narrow the regex and
pin each narrowing with an `examples_ok` fixture, so a later tweak can't
quietly widen it back. A rule that has never been probed isn't finished.

Some tells can't be regexes. The give-away is often an absence — a claim of
experience with no incident behind it — and a pattern can't see what isn't
there. Leave those out rather than approximating them into noise.

Fixtures are ours to write. `examples_bad` are synthetic; never paste a real
sentence found in the wild, however perfect a specimen it is. `examples_ok` may
quote public-domain prose with the source named in a comment. No collected
corpus belongs in the repo, on either side. See "Provenance" in `docs/SPEC.md`.

## Probe against real prose, not just fixtures

`examples_bad` and `examples_ok` are pins, not evidence. They only ever say
that the pattern still does what you already knew it did. Before a rule ships,
run it over a body of real human writing — hundreds of thousands of words, not
a handful of sentences — and read every hit. A rule that has only met its own
fixtures has not been probed, whatever the commit message says.

Match the reading to where the tool actually gets pointed. Forum comments and
19th-century novels are both real prose and neither one is a design doc, an
incident report or reference documentation, which is the register an agent
runs this on. A probe that finds nothing may only mean the corpus could not
contain the thing: 25 Gutenberg texts said `cleanly` was safe because Victorian
novels have no builds, and the same period read as an engineering manual has
it on the first page.

Three things that keep turning up, worth checking by name:

- **Narrow on structure, not on a list.** A deictic, a locative, a possessive,
  a determiner frame, a copula — these held up against a register they had
  never seen. Noun lists and allow-lists broke, every time, and each entry
  added to fix one false positive silenced the tell sitting behind it. If a
  narrowing is a list that keeps growing, the pattern is the wrong shape:
  match the tell as a closed set of frames rather than matching a common word
  and subtracting the exceptions.
- **A document is not a stream of sentences.** Bullets, lettered and numbered
  enumerations, form-field labels, citation lines, table entries, headings and
  transcribed speech all read as prose to a regex, and a rule that counts
  sentences will count them. `Phone q. Fax r. e-mail s.` is one form row;
  `Natl. Inst. Stand. Technol.` is one citation; `o Shop was not clean.` is a
  bullet. If a rule spans a sentence boundary, make it see the furniture so it
  can refuse it.
- **Time the scan on a real document.** Fixtures are short, so a pattern that
  backtracks catastrophically passes the whole suite in milliseconds and then
  hangs on the first PDF-extracted page it meets. Anything with a repeated
  group over an alternation wants an atomic group `(?>...)` or an upper bound.
  Scan a megabyte before shipping.

The standing corpus is RAID (Dugan et al. 2024, MIT): human BBC news, arXiv
abstracts, Wikipedia, recipes, reviews, books, poetry and reddit, each title
paired with gpt4, llama-chat and mistral-chat generations. `script/probe-raid
fetch` downloads it into `.corpus/` (ignored, never committed) and
`script/probe-raid RULE` prints notes per thousand words for human against model
text per domain, then every human hit for reading. A human rate near the model
rate is a reason to read the human hits for fairness, and it sets the rule's
severity; it does not decide whether the rule ships. `script/probe-raid
--time` scans the whole catalog over 8.7 MB and reports seconds per megabyte;
about 2 s/MB is normal, and a jump means a pattern backtracks. RAID has no
design docs or incident reports, so it is the floor, not the whole probe: a
narrowing that clears RAID still needs a read against the engineering register.
Its model side is 2023 text (gpt4, llama-chat, mistral-chat), so RAID is the
floor for false positives and no evidence about what current models write.

That read is `.corpus/registers`, the corpus for the fair-hit gate. Seven registers of
about 100k words each — READMEs, design docs, reference docs, incident reports,
guidance (18F guides), reports (Congressional Research Service) and blog posts
(18F) — all written before 2023, code removed. `script/probe-corpus fetch` builds it from
pinned sources, and `script/probe-corpus RULE` prints hits per thousand words per
register, then every hit with its file, line and passage. Reuse it rather than
building another. A judge rule reads a fixed 25,000-word sample per register,
makes paid calls, and prints what they cost. It reads at `--min-confidence low`,
the default, so it sees every hit a default run reports; rates from before
that change were read at medium and run lower. RAID stays the floor for rates;
the register corpus is where hits get read.

None of the reading is committed — see "Provenance" in `docs/SPEC.md`. What the
commit message carries is the numbers and the register: how much was read, what
kind of writing it was, how many hits, and how many survived reading them.

## Rationale stays lean

`rationale:` tells the reader why a construct reads as AI-written. Probing is
process, not payload — the corpus size, source list, and search mechanics that
justified a pattern belong in the commit message, not the shipped text. Cite a
number only when it's doing real work for the reader (why a rule sits at
`info`, why a narrowing exists); never as backup evidence for a call that's
already obvious on its face.

Tests: `bundle exec rspec`. The Gemfile holds only development gems (rspec, and retries for `script/calibrate`); run `bundle install` once.

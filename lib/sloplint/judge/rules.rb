# frozen_string_literal: true

module Sloplint
  module Judge
    # A rule is data. See docs/JUDGE.md "Rule model".
    #
    # unit: :paragraph, :sentence or :heading, what the question is about. A
    #   heading is asked about with the section under it.
    # severity: what the construct costs the prose -- "error", "warning", "info".
    # confidence: a ceiling on the note's confidence, and how likely a flag is a
    #   false positive, as in sloplint.
    # question: the System One question, verbatim in the shape the adapter sends.
    #   %{register} in the instructions is filled from --register.
    # flag: which answer makes a note. { level: 0 } for a score. The engine reads
    # only :level today; the noul shape in docs/JUDGE.md is what a first noul
    # rule adds back.
    # excerpt: which sentence of a paragraph the note points at -- :first, :last or :all.
    Rule = Data.define(
      :id, :category, :unit, :severity, :confidence, :question, :flag, :excerpt,
      :message, :suggestion, :examples_bad, :examples_ok, :rationale
    ) do
      def initialize(excerpt: :all, **rest) = super
    end

    # Levels run low to high; high is what a careful editor prefers. Each level
    # is a situation with examples, because the model judges each one on its
    # own against the text and a degree ("somewhat concrete") gives it nothing
    # to match.
    RULES = [
      # ── paragraph ───────────────────────────────────────────────────────────
      Rule.new(
        id: "particulars", category: "paragraph", unit: :paragraph, severity: "warning", confidence: "high",
        question: {
          "type" => "score",
          "instructions" => "Across the whole paragraph, how much can %{register} point to or look up?",
          "criteria" => [
            { "what" => "The paragraph names nothing specific: no person, place, number, date, title, product or quoted words; it could be about many different things.",
              "examples" => ["Effective collaboration is essential for any team. When people communicate openly, problems are solved faster and outcomes improve. Leaders should foster an environment where everyone feels heard."] },
            { "what" => "A few particulars, in a paragraph that is otherwise general.",
              "examples" => ["Most teams struggle with handoffs. At one company the fix was a shared checklist, and it helped. The lesson is that small process changes matter."] },
            { "what" => "Particulars throughout: most sentences carry a name, number, date, place or quotation.",
              "examples" => ["The checkout API returned 503 for 47 minutes on March 3. The TLS certificate for api.example.com had expired at 09:14. The renewal job had been failing since February 11 and posting to a Slack channel nobody read."] }
          ]
        },
        flag: { level: 0 }, excerpt: :all,
        message: "Paragraph names nothing a reader could check.",
        suggestion: "Put in the name, the number, the date or the quote the paragraph is really about.",
        examples_bad: [
          "Good documentation is important for any project. It helps new contributors get up to speed and reduces the burden on maintainers. Teams that invest in it tend to see better outcomes over time.",
          "Modern systems face many challenges around reliability. A thoughtful approach to monitoring and alerting can make a significant difference. Organisations should treat this as a priority rather than an afterthought."
        ],
        examples_ok: [
          "The deploy at 14:02 on Tuesday doubled p99 latency on the search endpoint. Grafana showed the connection pool pinned at 40 for eleven minutes. We rolled back to build 4187 and latency returned to 120 ms.",
          "RFC 2119 defines MUST, SHOULD and MAY. Section 6 of this draft uses all three. A reviewer on the list asked whether SHOULD in 6.2 was meant as MUST."
        ],
        rationale: "A paragraph with nothing in it a reader could check reads as written from outside the subject. Model prose in the registers this tool is for carries fewer particulars than human prose on the same topic, because the model has no incident, no ticket and no date to draw on. The judgment is about what the paragraph names, not whether what it names is true."
      ),
      Rule.new(
        id: "wrap-up", category: "paragraph", unit: :paragraph, severity: "warning", confidence: "high",
        question: {
          "type" => "score",
          "instructions" => "How does the paragraph end, for %{register}?",
          "criteria" => [
            { "what" => "The last sentence restates what the paragraph already said, sums it up, draws a general moral from it, or closes on a general hope or forecast that names nothing; it tells the reader nothing new.",
              "examples" => ["...Together, these factors make it a place worth visiting.", "...Ultimately, the decision reflects a broader shift in priorities.", "...Despite these challenges, the project's future looks promising."] },
            { "what" => "The last sentence adds a small qualification or a transition to what comes next.",
              "examples" => ["...Whether that holds in winter is another question.", "...The second problem is harder."] },
            { "what" => "The last sentence states a new fact, a particular, a number, a quote or a concrete consequence.",
              "examples" => ["...The fine was $2,400.", "...He was arrested at the airport on Tuesday."] }
          ]
        },
        flag: { level: 0 }, excerpt: :last,
        message: "Paragraph ends on a summary, a moral or a hope.",
        suggestion: "Cut the last sentence, or end on the fact.",
        examples_bad: [
          "The migration moved 40 tables in two weekends. Two of them needed manual fixes for timezone columns. The rollback plan was tested once on staging. Overall, careful planning made the migration a success.",
          "The parser rejects any line over 4,096 bytes. Longer lines come from the log shipper concatenating retries. We capped retries at three. In the end, understanding the root cause was what mattered most.",
          "The exporter drops any metric with more than 30 labels. Two of the billing dashboards went blank after the cardinality limit landed. The team rewrote both queries against the aggregated series. Despite these setbacks, the future of the metrics platform looks bright."
        ],
        examples_ok: [
          "The migration moved 40 tables in two weekends. Two of them needed manual fixes for timezone columns. The rollback plan was tested once on staging. Rollback took four minutes.",
          "The parser rejects any line over 4,096 bytes. Longer lines come from the log shipper concatenating retries. We capped retries at three and the rejections stopped on the 14th.",
          "The exporter drops any metric with more than 30 labels. Two of the billing dashboards went blank after the cardinality limit landed. The team rewrote both queries against the aggregated series. Despite these setbacks, the replacement exporter ships on October 3."
        ],
        rationale: "A paragraph that closes on a summary of itself tells the reader nothing they did not have one sentence earlier. Human prose in the registers this tool is for closes on a fact or a consequence; model prose closes on a moral."
      ),
      Rule.new(
        id: "throat-clearing", category: "paragraph", unit: :paragraph, severity: "info", confidence: "high",
        question: {
          "type" => "score",
          "instructions" => "How does the paragraph begin, for %{register}?",
          "criteria" => [
            { "what" => "The first sentence announces the topic in general terms or states something every reader already knows before anything particular is said.",
              "examples" => ["Cooking is an important part of daily life for many people.", "In today's fast-paced world, technology plays a vital role."] },
            { "what" => "The first sentence frames the topic but with a particular in it.",
              "examples" => ["Most recipes for risotto call for constant stirring."] },
            { "what" => "The first sentence goes straight to a particular: a person, an event, a number, a step, a claim someone could dispute.",
              "examples" => ["Sania Mirza won the Hyderabad Open on Sunday.", "Add the rice and stir for one minute."] }
          ]
        },
        flag: { level: 0 }, excerpt: :first,
        message: "Paragraph opens by announcing its topic.",
        suggestion: "Start with the first particular the paragraph gets to.",
        examples_bad: [
          "Caching is a widely used technique in software systems. Our service caches search results for 30 seconds. The hit rate on Tuesday was 91 percent. Misses go to Postgres.",
          "Incident response is a critical part of running any production service. The pager fired at 03:12. The on-call engineer restarted the queue consumer at 03:20. Backlog cleared by 03:41."
        ],
        examples_ok: [
          "Our service caches search results for 30 seconds. The hit rate on Tuesday was 91 percent. Misses go to Postgres, which held at 400 queries a second.",
          "The pager fired at 03:12. The on-call engineer restarted the queue consumer at 03:20. Backlog cleared by 03:41."
        ],
        rationale: "An opening sentence that tells the reader the topic matters, before saying anything about it, is a warm-up the writer needed and the reader did not. Humans do it too, abstracts especially, which is why this is info and not warning; it is dead weight either way."
      ),
      Rule.new(
        id: "same-weight", category: "paragraph", unit: :paragraph, severity: "info", confidence: "low",
        question: {
          "type" => "score",
          "instructions" => "Does this paragraph mark which of its sentences are facts, which are inferences and which are the writer's opinions, for %{register}?",
          "criteria" => [
            { "what" => "It mixes facts, inferences and opinions and marks none of them: a guess or a judgment is stated as flatly as a measurement, with no probably, we think, likely, and no reason or evidence given for it, and every sentence is a conclusion.",
              "examples" => ["The outage was caused by the cache. The cache had been misconfigured for months. Nobody noticed because monitoring was inadequate. This is a systemic failure. The fix is straightforward."] },
            { "what" => "It mixes kinds of claim and marks some: one inference or opinion is flagged as such, the rest are flat.",
              "examples" => ["The outage was probably caused by the cache. The cache had been misconfigured for months. Nobody noticed. This is a systemic failure."] },
            { "what" => "Every inference and opinion is marked as such or comes with its reason or evidence in the paragraph, or the paragraph is only facts, steps or events with no inference or opinion in it.",
              "examples" => ["The cache returned stale entries for 40 minutes; that is in the logs. We think the misconfiguration dates from the March deploy, though nobody has confirmed it.", "Set the flag to false. Restart the worker. Check the queue depth after five minutes."] }
          ]
        },
        flag: { level: 0 }, excerpt: :all,
        message: "Every sentence carries the same weight.",
        suggestion: "Say which claims are measured and which are guesses, and give the judgment its evidence.",
        examples_bad: [
          "The deploy broke checkout. The root cause was the schema change. The schema change was not reviewed properly. Review practices need to improve. Customers were affected for an hour.",
          "The new index made the query fast. The old plan was doing a full scan. Full scans are a sign of a missing index. The team should audit the other tables. This will prevent future incidents."
        ],
        examples_ok: [
          "Checkout returned 500 for 58 minutes; that is in the load balancer logs. The schema change at 14:02 is the likely cause, since the errors start two minutes after it, but we have not reproduced it in staging. If it is the cause, the two other services on the same table are exposed too.",
          "Create the index concurrently so the table stays writable. Watch pg_stat_progress_create_index until it finishes. Then run the dashboard query once and compare the plan."
        ],
        rationale: "A paragraph in which a measurement, an inference and an opinion all arrive as flat conclusions gives the reader no way to weigh any of it. Human prose in these registers marks its guesses and gives its judgments a reason; model prose delivers every sentence at the same certainty. The escape clause for paragraphs that are only facts, steps or events is the fairness narrowing: a reference page is flat by design. Low: a design document argues in flat sentences on purpose."
      ),

      Rule.new(
        id: "self-narration", category: "paragraph", unit: :paragraph, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Does this paragraph say something about its subject, or does it signpost the document, for %{register}?",
          "criteria" => [
            { "what" => "Most sentences signpost: they tell the reader what this text will do, is doing or has done, what comes first and next, what a section covers, what the reader should take from it. Not a paragraph whose subject happens to be documents or writing.",
              "examples" => ["This section describes the approach. First we outline the constraints. Next we present the design. Finally we discuss the trade-offs, which the reader should keep in mind."] },
            { "what" => "The paragraph says something about its subject. At most one sentence signposts; the rest carry facts, decisions, rules or events, and a style guide's rules about documents count as its subject.",
              "examples" => ["Two constraints shaped the design. The queue had to survive a region loss, and no message could be delivered twice. The rest of this section is about the second one.", "The queue had to survive a region loss, and no message could be delivered twice. The first ruled out a single Redis. The second ruled out at-least-once delivery without an idempotency key."] }
          ]
        },
        flag: { level: 0 },
        excerpt: :all,
        message: "Paragraph narrates the document instead of saying something.",
        suggestion: "Cut the signposts and start with the first fact.",
        examples_bad: [
          "This document is organised as follows. The first part sets out the background. The second part walks through the proposed change. The final part covers open questions, which we return to at the end.",
          "In this section we explain the migration plan. We begin by describing the current state. We then outline each step in order. We close with the rollback procedure, which readers should review carefully.",
          "The users table has 40 million rows. What follows describes how it moves. The steps are given in the order they run. Each step names the check that must pass before the next one starts, and the reader should note where the rollback points are."
        ],
        examples_ok: [
          "Three things have to move: the users table, the sessions cache and the cron jobs that read both. The table goes first because the cache is rebuilt from it. The cron jobs move last, after a week of both stores running side by side.",
          "The rollback is one command. It repoints the alias at the old index and leaves the new one in place. Nothing is deleted until the alias has sat on the old index for a day."
        ],
        rationale: "A paragraph whose sentences are about the document, what comes first, what a section covers, what the reader should take away, tells the reader nothing about the subject; it is a table of contents in prose. throat-clearing sees only the first sentence; this rule is for the paragraph whose bulk is signposting. Two levels, so the score is the probability of the flag and nothing else, and the one-sentence signpost every section opens with sits on the clean side by name. Abstracts and the introductions to standards signpost by convention, so it starts at info."
      ),

      Rule.new(
        id: "promotional", category: "paragraph", unit: :paragraph, severity: "warning", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "How does this paragraph evaluate its subject, for %{register}?",
          "criteria" => [
            { "what" => "Every evaluative word is favorable, nothing is measured against anything, and no drawback, cost or failure appears.",
              "examples" => ["The platform offers a robust and flexible foundation. Teams benefit from its intuitive design and strong community. It continues to evolve to meet modern needs."] },
            { "what" => "Evaluation is absent, or a judgment comes with the measure behind it, or a drawback, cost or failure is in the paragraph.",
              "examples" => ["The platform is robust and flexible. Cold starts are slow, around two seconds, but teams find the design intuitive.", "p99 latency is 120 ms on the benchmark in the repo. Cold starts are two seconds, which rules it out for the webhook path. The maintainers closed 40 of 52 issues filed this year."] }
          ]
        },
        flag: { level: 0 },
        excerpt: :all,
        message: "Paragraph praises its subject and measures nothing.",
        suggestion: "Give the number behind one claim and name one drawback.",
        examples_bad: [
          "The new scheduler is a powerful and elegant addition to the platform. It delivers excellent throughput while remaining simple to operate. Teams across the organisation are already seeing the benefits.",
          "The library provides a clean, modern interface for working with queues. Its thoughtful design makes common tasks effortless. It is a great fit for projects of any size."
        ],
        examples_ok: [
          "The new scheduler moves 12,000 jobs a minute on the staging cluster, up from 4,000. It needs a Redis 7 instance of its own, which is a new cost. Two teams have moved to it; the billing team is waiting on the retry fix.",
          "The library wraps the queue API in about 400 lines. Enqueue, dequeue and ack are one call each. It does not do scheduling or priorities; if you need those, use the vendor's client."
        ],
        rationale: "A paragraph in which every judgment is favorable, none is measured and no cost appears is copy, whatever it is attached to. The regex catalog's puffery-words sees the watch words; this rule sees the paragraph that is positive without any of them. Two levels, so the score is the probability of the flag. A README is allowed to like its project, so the clean side is wide: one measure or one drawback anywhere in the paragraph is enough. Warning because no human paragraph in news or abstracts flagged and model paragraphs did in both; medium because the question has two parts."
      ),

      Rule.new(
        id: "set-piece", category: "paragraph", unit: :paragraph, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Does any sentence in this paragraph make its point through a device written as a line, or does every sentence state its point plainly, for %{register}?",
          "criteria" => [
            { "what" => "At least one sentence, anywhere in the paragraph, is a device: a reversal or mirror built as a line (one short sentence set against the next, a thing is A and another is not, shared everywhere and understood nowhere), a slogan, a maxim, a coined figure, or a payoff line that tells the reader what the facts around it add up to. A line in quotation marks counts when the document writes it for someone to say or print: a script line, a tagline, a line a speaker will open a talk with.",
              "examples" => ["The pitch opens on one slide. \"The product is new. The problem isn't.\" Then the founder walks through the numbers.", "Every team logs to the same bucket. Each team wrote its own parser. The data is shared everywhere and understood nowhere."] },
            { "what" => "Every sentence states a fact, decision, step or event. A contrast between two cases is carried by the facts of each case. A quotation that reports words someone already said, in an interview, a match report, a statement or a meeting, is a fact about what they said, even when their words are a device.",
              "examples" => ["The job runs in staging and fails in production. Production's service account has no write access to the export bucket. We granted the role on Tuesday.", "The mayor told reporters on Friday, \"The budget is tight. Our streets aren't optional.\" The council votes on the plan next week.", "At the review, the database lead said, \"We can't shard this table until the foreign keys are gone.\" The team agreed to drop both keys first. That work starts next sprint."] }
          ]
        },
        flag: { level: 0 },
        excerpt: :all,
        message: "A sentence in this paragraph makes its point through a device.",
        suggestion: "Find the line built as a turn and say its point plainly.",
        examples_bad: [
          "The new search index went live on Monday. Queries that took two seconds now take two hundred milliseconds. The index is new. The questions people ask it aren't. Most of them still come from the same three dashboards.",
          "The launch video runs ninety seconds. It ends on the founder looking into the camera and saying one line: \"We didn't build a faster checkout. We built a reason to come back.\" The last frame is the logo on black.",
          "The migration moved forty tables over two weekends. The schema barely changed; the people who own it changed completely. Three of the five original owners have left, and nobody has picked up the billing tables."
        ],
        examples_ok: [
          "The new search index went live on Monday. Queries that took two seconds now take two hundred milliseconds. Most queries still come from the same three dashboards, so we tuned the index for their filters first.",
          "The launch video runs ninety seconds. It ends on the founder explaining why the company built its own payments service, then cuts to the logo. Legal asked us to drop one claim about settlement times, which we did.",
          "The job runs in staging and fails in production. Production's service account has no write access to the export bucket. We granted the role on Tuesday, and the job has passed every night since.",
          "At the review, the database lead said, \"We can't shard this table until the foreign keys are gone.\" The team agreed to drop both keys first. That work starts next sprint.",
          "The mayor told reporters on Friday, \"The budget is tight. Our streets aren't optional.\" The council votes on the plan next week. Road repairs take up a third of the draft budget."
        ],
        rationale: "A reversal, mirror, slogan or maxim set in the middle of a paragraph reads as a line written to be quoted, not as one more fact. A line in quotation marks written for someone to say, a script line or a tagline, counts; a quotation reporting what someone already said does not, because news quotes people and their devices are part of the story."
      ),

      # ── sentence ────────────────────────────────────────────────────────────
      Rule.new(
        id: "stock-figure", category: "sentence", unit: :sentence, severity: "warning", confidence: "high",
        question: {
          "type" => "score",
          "instructions" => "Does `target` use figurative language, and if so, is the figure specific to this situation or a stock phrase? A word or phrase is a name the writer chose, not a figure, when `target` sets it in code as a command or identifier, when it is one of a set of options, verdicts, statuses or modes that the paragraph names or lists together, or when it is a term defined in this paragraph, the defining sentence included. Set aside only that span and judge every other word of the sentence as usual: a stock figure elsewhere in the sentence still counts. Bold used only for emphasis is not a name: a lone bold phrase the paragraph never sets up as a name is judged like plain prose.",
          "criteria" => [
            { "what" => "Uses a stock figure or idiom anyone could use about anything: shouting into the void, double-edged sword, low-hanging fruit, moving the needle, a journey, a landscape, unlock, navigate.",
              "examples" => ["The alert was shouting into an empty room.", "This unlocks a whole new landscape of possibilities."] },
            { "what" => "Uses a figure that could only have been made for this situation and that tells the reader something literal words would not.",
              "examples" => ["The renewal script was a smoke detector with the battery pulled.", "The RFC hums rather than votes."] },
            { "what" => "Uses no figurative language, or only names the writer chose (a status, an option, a command), or the figure is inside a quotation that reports what someone said in an interview, a match report, a statement or a meeting, or inside reported speech that gives what a named or described person already said in other words (X said that ..., X told us ...): the writer reports those words, not chooses them. A line in quotation marks that the document writes for someone to say or print, a script line or a tagline, is the writer's own and is judged as usual.",
              "examples" => ["The certificate expired at 09:14 and the load balancer rejected every handshake.", "Nobody read the channel.", "Tickets move through **open**, **on ice** and **closed**.", "\"We were up against the wall all season,\" the coach told reporters after the final."] }
          ]
        },
        flag: { level: 0 },
        message: "Stock figure of speech.",
        suggestion: "Try the literal words. If they say the same thing, use them. Keep the figure if the literal words lose something the reader needs, or if the reader's field uses it as the plain name for the thing.",
        examples_bad: ["Migrating the auth service turned out to be a double-edged sword.", "We picked the low-hanging fruit first and moved the needle on latency.", "The reviewer sent the proposal back to the drawing board.", "Moving to the new queue was a **game-changer** for the on-call rota.", "Our answer to flaky builds is the **silver bullet** everyone wanted: retry every step.", "The nightly job writes its errors to `sync-errors.csv`, and so far they are only the tip of the iceberg.", "The school fair raises money for the library. Its flyer will say: \"Together we can move mountains.\""],
        examples_ok: ["Migrating the auth service cut login time by half and broke password reset for a day.", "The retry loop kept redialing a number the kernel had already disconnected.", "The reviewer returns one of three verdicts: **ship it**, **back to the drawing board**, or **shelve**.", "Run `burn-the-boats` to delete the staging stack and its volumes.", "We call a deploy that skips the canary a cold start. The cold start on Tuesday took checkout down for nine minutes.", "The club's chairman spoke to reporters after the vote. \"This deal is a game-changer for the academy,\" he said. The board approved the sale nine votes to two.", "The plumber said the old pipes were a ticking time bomb."],
        rationale: "A figure anyone could use about anything tells the reader nothing about this case. Model prose reaches for the stock figure where human prose in these registers says the literal thing or makes a figure to fit. A command in code, one of a set of options the paragraph lists, or a term the paragraph defines is a label, not a figure. Bold counts only when the paragraph sets the phrase up as a name. A quotation reporting what someone said is a fact about their words, so a figure in it is theirs, not the writer's."
      ),
      Rule.new(
        id: "no-news", category: "sentence", unit: :sentence, severity: "warning", confidence: "high",
        question: {
          "type" => "score",
          "instructions" => "Does `target` tell %{register} something they did not already know?",
          "criteria" => [
            { "what" => "Defines a term the reader owns, or explains something every reader of this kind already knows, or tells the reader, in the second person, about their own past actions or their own past words — something they know because they did it or said it, however specific.",
              "examples" => ["A cache stores data so it can be served faster later.", "An RFC is a document published by the IETF.", "You led the payments migration and then ran the platform team for two years.", "You said yourself the on-call load is the main reason to move."] },
            { "what" => "States something the reader could have guessed from the sentences before it, or a general truth that needed no saying.",
              "examples" => ["Outages are bad for customers.", "Consensus is important in standards work."] },
            { "what" => "Tells the reader a fact, number, decision, or reason they did not have before reading it.",
              "examples" => ["The renewal API changed on August 27 to require a new header.", "The chair may proceed when the objection is heard but not sustained."] }
          ]
        },
        flag: { level: 0 },
        message: "Explains what this reader already knows.",
        suggestion: "Cut it, or replace it with the fact this reader does not have.",
        examples_bad: ["To sign in, you type your username and then your password, and the site checks that they match.", "Before merging, a pull request is read by reviewers who comment on the diff and approve or ask for changes.", "When the billing jobs moved to the new queue in March, you were the one who signed off on it.", "In your memo to the board last spring, you argued we should drop the Oracle licence before it renewed."],
        examples_ok: ["The composite index on (tenant_id, created_at) cut the dashboard query from 900 ms to 40 ms.", "The flaky test was reading the clock; pinning it to a fixed time fixed 30 of the 31 failures.", "You will need a staging account before Monday.", "Rotate the deploy key before Friday's handoff."],
        rationale: "A sentence that defines a term the reader owns is written for a reader who is not there. Model prose explains; human prose in these registers assumes. The same goes for reading a reader's own past back to them: a fact is not news just because it is specific, if the reader is the one who lived it."
      ),
      Rule.new(
        id: "self-credit", category: "sentence", unit: :sentence, severity: "info", confidence: "low",
        question: {
          "type" => "score",
          "instructions" => "Does `target` tell %{register} something about the subject, or does it credit this document or its writer with a stance or a virtue?",
          "criteria" => [
            { "what" => "The sentence is about this text: how it is written, or what it will and will not conclude. It credits the text, or the writer as the writer of it, with a stance or a virtue the reader cannot check against anything: how fair, careful, candid or modest the writing is, that it withholds a verdict or hands the verdict over, that it stays out of an argument. Delete it and the reader has lost no fact about the subject. Its subject may be the document, the writer, we, or a passive that names no one.",
              "examples" => ["The figures here are set out without spin.", "We have kept our own opinion out of this account."] },
            { "what" => "The sentence tells the reader something about the subject: a fact, a number, a decision, a finding, a limit of the evidence, or an absence stated as a finding. A sentence whose subject is a document is on this side when it says what that document contains, covers or leaves out, or where the reader should look instead, and when the document is itself the subject matter: another report, a contract, a rule in a style guide. A sentence that only says what this document covers, what it will explain next or why it explains it, crediting it with nothing, is a signpost, not a stance, and is on this side. A sentence that tells the reader what to do, in the imperative or the second person, is advice about its subject, even when the advice is to be honest, careful or clear. A sentence about what the writer or the writer's organization does, values, believes, plans, regrets or is grateful for, outside the writing of this text, is about the subject, however warm or proud: its stance is toward the work, not toward this text. A sentence that makes no claim, such as a heading, a byline, a sign-off, a label, a question or a fragment without a verb, is on this side.",
              "examples" => ["No one counted the calls the old line dropped.", "This brief covers federal grants only; tribal programs are in a companion brief.", "The county's style guide asks for dates written as day, month, year.", "The next section lists the costs by year.", "We read every support ticket before we plan the next release.", "Methods"] }
          ]
        },
        flag: { level: 0 },
        message: "Credits the document with a stance instead of saying something about the subject.",
        suggestion: "Cut it. If it marks where the evidence stops, say what was not measured or where the reader can look.",
        examples_bad: [
          "We stop short of saying whether the tool raised the scores.",
          "This review gives the two vendors equal room and favours neither.",
          "Whether the merger should go ahead is left open in these pages, for the committee to settle.",
          "The clinic saw 410 patients in March, up from 260 in January. Wait times fell from five weeks to three. The note sticks to what was counted and lets these numbers speak for themselves."
        ],
        examples_ok: [
          "The two charity clinics publish their own annual review, so their patients are not in these figures.",
          "Nobody recorded how many families were turned away before the second site opened.",
          "The 2022 inspection report recommends no penalty for the late filings.",
          "A grant report names the period it covers in its first line.",
          "Twelve sites is too few to tell whether the tool or the new manager raised the scores.",
          "This memo describes the three sites and what each one changed.",
          "The intake forms were scanned and filed in the second week of the trial.",
          "The outage ruined an evening for the teams on call, and that is on us.",
          "The office holds that a benefits form nobody can finish on a phone is a broken form.",
          "From the county budget office, March 2023",
          "Mark each estimate as one and give its range.",
          "How the backup failed comes first; the fixes follow it."
        ],
        rationale: "A writer told to be fair or restrained often writes the sentence that says it was: the account is balanced, the verdict is the reader's, no conclusion is drawn. The reader can check none of it and learns nothing about the subject; delete the sentence and no fact goes with it. A scope statement is different: it tells the reader where coverage stops and where to look, so it passes, as do an absence stated as a finding, a limit of the evidence, a sentence about another document and a one-sentence signpost, which self-narration lets through on purpose. A writer's apology, thanks, values or plans are about the work, not the text, and pass too. positive-form reads how a claim is made; this reads what it is about. Low, because most of what it flags in prose people wrote is something else, an editorial note or a request, so a note is a place to look."
      ),
      Rule.new(
        id: "said-before", category: "sentence", unit: :sentence, severity: "info", confidence: "low",
        question: {
          "type" => "score",
          "instructions" => "Find the claim `target` makes, then look for it above. Has %{register} already been told what `target` says, by a sentence above it?",
          "criteria" => [
            { "what" => "A sentence above `target` (in `earlier`, or before `target` in `paragraph`) already makes the same claim, and `target` adds no fact, number, reason, condition or step to it. It counts when `target` says it in other words, sums it up, tells the reader what something already described is called, when the text above already used that name, or attributes what was already attributed, or points back with again, as noted above or to recap.",
              "examples" => ["...To recap, a failed job is retried twice and then dropped.", "...These copies are what we call snapshots.", "...In other words, every write needs a lock."] },
            { "what" => "`target` refers back to something above but tells the reader something about it they did not have: a new fact, number, reason, consequence, condition, exception or step.",
              "examples" => ["Snapshots older than a week are deleted unless someone pins them.", "The lock is released after thirty seconds even if the write has not finished."] },
            { "what" => "No sentence above makes the claim in `target`. Or `target` makes no claim: it is a heading, a label, a caption, a name, a sign-off, a greeting, a question, an exclamation, or a fragment without a verb.",
              "examples" => ["The service moved to the new region in May.", "Configuration", "Figure 3. Write path"] }
          ]
        },
        flag: { level: 0 },
        message: "Says again what the text above already said.",
        suggestion: "Cut it, or move the earlier statement here if this is where the reader needs it.",
        examples_bad: [
          "A tombstone is a marker the ledger writes in place of a deleted row, so that every replica learns the row is gone. The ledger keeps its tombstones for ten days.\n\nThe idea came from the storage team in 2021. Replicas that were offline during a delete kept serving the deleted row, so the team stopped removing rows and wrote a marker in their place instead. Each replica copies the marker when it comes back. The team called these markers tombstones.",
          "A runbook is a page of numbered steps that the on-call engineer follows during an incident, written so that anyone on the rota can follow it half asleep.\n\nThe practice started on the billing team after the March outage. Priya Natarajan wrote down the twelve steps she had taken to restore the ledger, numbered them, and pinned the page in the on-call channel. Pages of numbered steps like hers became known as runbooks.",
          "The importer skips any row dated in the future. Skipped rows are counted in the summary line at the end of the run. In short, rows dated in the future are never imported."
        ],
        examples_ok: [
          "The idea came from the storage team in 2021. Replicas that were offline during a delete kept serving the deleted row, so the team stopped removing rows and wrote a marker in their place instead. Each replica copies the marker when it comes back. The team called these markers tombstones.",
          "A runbook is a page of numbered steps that the on-call engineer follows during an incident, written so that anyone on the rota can follow it half asleep.\n\nThe billing team wrote the first runbook after the March outage. It had twelve steps and took forty minutes to follow.",
          "The restore finished at 03:10 and every bucket passed its checksum.\n\nThanks for your patience,\nthe storage team"
        ],
        rationale: "A sentence that names, defines or attributes what the text above it already named, defined or attributed tells the reader nothing, and usually means a paragraph was moved: the history once came first and its last sentence was where the term was named. The request carries the text above the sentence's paragraph under the same heading, bounded to the nearest 1,500 characters, so the rule cannot see a repeat from another section or from further back."
      ),
      Rule.new(
        id: "names-nothing", category: "sentence", unit: :sentence, severity: "warning", confidence: "high",
        question: {
          "type" => "score",
          "instructions" => "How concrete is `target`? Judge only what its nouns and verbs name.",
          "criteria" => [
            { "what" => "Names no specific thing. Its nouns are categories or abstractions such as process, factor, framework, aspect, solution, approach, value, experience, and its claim could be made about many different situations. Nothing in its paragraph makes this claim checkable, even if the paragraph names other things: pointing back at something the paragraph named, with these or this design, does not make a new general claim about it checkable.",
              "examples" => ["This approach provides significant value across a range of use cases.", "It is important to consider the various factors involved in the process."] },
            { "what" => "Names the kind of thing it is about but not which one. A reader knows the topic but could not point to, count, or look up the thing. Or it is a fragment with no verb, or a whole sentence of four words or fewer, that the next sentence of its paragraph spells out.",
              "examples" => ["The service caches responses to reduce load on the database.", "Some users reported slow page loads after the update."] },
            { "what" => "Names a specific thing a reader could point to, count, look up, or check: a named system, a number, a date, a person, a quoted line, a particular event. Or it reports the words that a named or described person said, quoted or in reported speech: what they said is the particular.",
              "examples" => ["The checkout API returned 503 for 47 minutes on March 3 after the TLS certificate for api.example.com expired.", "RFC 2119 defines MUST, SHOULD and MAY for use in standards text."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence names nothing specific.",
        suggestion: "Name the system, the number, the person or the event.",
        examples_bad: ["This approach delivers meaningful improvements across a variety of scenarios.", "Several factors contributed to the overall outcome of the initiative.", "The retry queue holds 200 jobs and drains every 30 seconds. Over time, small gaps like these tend to grow into larger problems across the organisation."],
        examples_ok: ["The search endpoint returned 503 for 47 minutes on March 3.", "Section 4.2 of RFC 7230 says a proxy MUST NOT forward a hop-by-hop header.", "Idempotent. Running the migration twice leaves the schema at version 14 and logs one skip line.", "Retries back off 1, 2, 4 and 8 seconds, then give up. That schedule keeps a failing job from holding its worker for long.", "\"There are a lot of moving parts in this kind of work,\" the site foreman said.", "Our mentor said that good process makes a real difference in the long run."],
        rationale: "A sentence whose nouns are all categories could be about anything, and reads as written by someone who was not there."
      ),
      Rule.new(
        id: "ends-on-verdict", category: "sentence", unit: :sentence, severity: "info", confidence: "high",
        question: {
          "type" => "score",
          "instructions" => "How does `target` end? Look at its last clause and last word.",
          "criteria" => [
            { "what" => "Ends on a clause that evaluates, sums up, or draws a moral from what the sentence just said: a verdict, a flourish, or a restating tail such as which matters, making it clear, and that is the point.",
              "examples" => ["The alert fired but nobody saw it, which is the real lesson here.", "We shipped the fix in an hour, a clean, well-bounded failure with a clean, well-bounded fix."] },
            { "what" => "Trails off on a qualifier, an afterthought, or a weak word: a preposition, a pronoun, an adverb like though or however, or a parenthetical.",
              "examples" => ["The cache helped, at least somewhat, I think.", "It worked, though."] },
            { "what" => "Ends on the word or fact that carries the sentence.",
              "examples" => ["The certificate expired.", "The renewal script had been failing for three weeks."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence ends on a verdict about itself.",
        suggestion: "End on the fact. Cut the tail that grades it.",
        examples_bad: ["The queue drained in six minutes, which shows how much the right architecture matters.", "We rotated the key before the deadline, a small win that speaks to the team's discipline."],
        examples_ok: ["The queue drained in six minutes.", "We rotated the key at 16:40, twenty minutes before the deadline."],
        rationale: "A tail that tells the reader what to think of the fact just stated is the writer grading their own sentence. Human prose in these registers ends on the fact."
      ),
      Rule.new(
        id: "trailing-gloss", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Does `target` end on a participial clause, and if so what does the clause do, for %{register}?",
          "criteria" => [
            { "what" => "The sentence ends on a comma and an -ing clause that interprets what came before it, with the event or fact as its subject: something highlights, reflects, underscores, signals or demonstrates a broader point the sentence did not establish.",
              "examples" => ["Latency fell by half after the change, demonstrating the team's commitment to performance.", "The library gained 2,000 stars in a month, reflecting growing interest in local-first tools."] },
            { "what" => "No such clause: the sentence ends on no participial clause, or its trailing clause adds a fact or a consequence, or its subject is a person or thing doing something.",
              "examples" => ["Latency fell by half after the change, freeing enough budget to drop the second replica.", "She left at noon, taking the only key with her.", "The library gained 2,000 stars in a month."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence ends on an -ing clause that draws its own moral.",
        suggestion: "Cut the clause, or make the point its own sentence with a fact in it.",
        examples_bad: [
          "The queue drained in six minutes, highlighting the value of the new architecture.",
          "Adoption doubled in the second quarter, underscoring the growing importance of developer experience."
        ],
        examples_ok: [
          "The queue drained in six minutes, leaving the consumers idle until the next batch.",
          "Adoption doubled in the second quarter, driving the support backlog past 400 tickets."
        ],
        rationale: "A sentence that ends on a comma and an -ing clause whose subject is the fact just stated, and whose verb interprets it (highlighting, reflecting, underscoring), is the writer tacking a moral onto a fact. The regex catalog's trailing-significance-participle sees only a short list of verbs; the construction turns on what the clause does, which is a reading. Two levels, gloss or not, so the score is the probability of the gloss and nothing else. Medium because the question has two parts, and info because the trailing clause that adds a consequence is fine and the model has to tell the two apart."
      ),
      Rule.new(
        id: "unnamed-authority", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "If `target` attributes a claim to someone, or calls it known, who, for %{register}?",
          "criteria" => [
            { "what" => "To an authority the reader could not find and that speaks for nobody in particular: experts, studies, research, observers, analysts, critics, fans, pundits, many, some, it is widely believed; or the claim is only called known, with nobody in the sentence or its paragraph who found it: a known cause, it is well known that, as is widely known.",
              "examples" => ["Experts agree that the migration reduced operational risk.", "Studies show that smaller pull requests get better reviews.", "Many believe the old scheduler was the real bottleneck.", "It is well known that users abandon a form after the third required field."] },
            { "what" => "To a named person, body, document or dataset the reader could go to, or to a source that speaks for a body and the register quotes by convention (officials, a spokesperson, the company, a court, police), or to prior work in a register that keeps its citations elsewhere (an abstract's existing methods, previous studies), or to a known fact the sentence or its paragraph cites, or the sentence makes the claim in its own voice. In an abstract, and only there, a result the field is said to know is prior work however it is phrased: an abstract that opens \"it is well known that the lattice is rigid\" or \"the solver is known to diverge on sparse inputs\" is pointing at the literature. A person or group described as known or well known is a reputation, not a claim, and attributes nothing.",
              "examples" => ["The April postmortem counts three fewer pages a week since the migration.", "A spokesperson for the airline said the flight was cancelled because of crew hours.", "The migration reduced pages from nine a week to six."] }
          ]
        },
        flag: { level: 0 },
        message: "Claim attributed to someone the reader cannot find.",
        suggestion: "Name the source, or say it yourself.",
        examples_bad: [
          "Research suggests that teams with a single on-call rotation recover faster.",
          "Many in the industry expect event-driven designs to dominate within a few years.",
          "Long-lived feature branches are a known source of merge pain."
        ],
        examples_ok: [
          "The 2024 DORA report puts the median recovery time for teams with one rotation at under an hour.",
          "Officials said the bridge would stay closed until the inspection was complete.",
          "Existing methods segment the vessel tree slice by slice and lose the branching structure between slices.",
          "Long-lived feature branches are a known source of merge pain: in our 2023 repository audit, branches open longer than two weeks hit three times as many conflicts.",
          "A well-known campaigner for cycle lanes told the council that the painted lanes on Mill Road had halved cyclist injuries."
        ],
        rationale: "A claim handed to experts, studies or many is a claim the reader cannot check and the writer has not owned. The regex catalog's vague-attribution sees three fixed frames; this is the reading of who is being cited, so \"studies show\" and \"research suggests\" and a bare \"many believe\" are caught and a source the register names by convention, officials, a spokesperson, the company, is not. Two levels. Info because news attributes to unnamed officials by convention, and an abstract to prior work, and the rule must let both through. An appeal to what is \"known\" hands the claim to everyone, and so to no one."
      ),
      Rule.new(
        id: "stated-stakes", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "If `target` says something matters, does it say why, for %{register}?",
          "criteria" => [
            { "what" => "It asserts importance, centrality or consequence (crucial, critical, central, vital, essential, key, matters, shapes everything that follows) and gives no fact, number or consequence that shows it.",
              "examples" => ["Getting the retry policy right is critical to the success of the whole system.", "Observability is essential for any modern platform."] },
            { "what" => "It states the consequence and lets the reader weigh it, or points to where the reason is, or the sentence right after it in the paragraph gives the reason, or it makes no importance claim: a rule, a requirement, a fact or a signpost is not a claim of importance, and quoted speech belongs to the speaker, not the writer.",
              "examples" => ["A retry policy without jitter took the payment service down twice in March.", "The retry policy matters more than it looks, for reasons the next section covers.", "Both pieces are required.", "The retry policy is three lines in config/queue.yml.", "\"It is an important period for the club and I am concentrating on that,\" he said."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence says this matters and not why.",
        suggestion: "Replace the importance claim with the consequence.",
        examples_bad: [
          "Choosing the right serialization format is crucial for the long-term health of the platform.",
          "Documentation plays a vital role in the success of any engineering organisation."
        ],
        examples_ok: [
          "The serialization format is the one thing we cannot change after launch, because every client pins it.",
          "Nobody could find the runbook during the March outage, so the page took 40 minutes to route.",
          "The serialization format matters more than anything else in this design. Every client pins it, so it cannot change after launch.",
          "\"This is a massive game for us and everyone knows what is at stake,\" the captain said."
        ],
        rationale: "A sentence that says a thing is crucial, vital or central and gives nothing to weigh asks the reader to take the stakes on trust. The sentence after it counts: a design document often states the stakes in one sentence and the reason in the next, and the model sees the paragraph. Human prose in these registers states the consequence and lets it carry the weight. ends-on-verdict flags a sentence that ends on a judgment of the fact it just stated; this is the importance claim, wherever it sits and whether or not a fact follows. Two levels."
      ),
      Rule.new(
        id: "corrective-contrast", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Is `target` built as a contrast (not A but B, not just A, not only A but also B, less A than B, A rather than B) whose denied half denies nothing %{register} held, so it only sets up the other half?",
          "criteria" => [
            { "what" => "A straw contrast. The denied half is a position the reader was never shown to hold, often a broad framing (about A, just A, only A), and it is there so the other half sounds like a correction: not A but B, isn't A, it's B, not just A, it is B, not only A but also B, or a point granted and then taken back. Drop the denied half and the reader loses nothing.",
              "examples" => ["The new dashboard isn't about charts, it's about clarity.", "The rewrite will not only shorten the build but also lift the mood of the whole team.", "This migration is not about the database, it is about how we work."] },
            { "what" => "A real correction, or no contrast. The denied half heads off a specific mistake the reader could make with the thing described (a wrong value, field, command or cause); or the sentence names specific things (types, fields, settings, hosts, values, commands) and says which one applies; or it states a limit or an exception the reader needs; or it sets nothing aside.",
              "examples" => ["Pass the path to the config file, not the directory that holds it.", "The cache is keyed on the user ID rather than the session ID, so a new login keeps the old entries.", "The flag stops writes but still serves reads.", "The alert posted to a channel nobody read."] }
          ]
        },
        flag: { level: 0 },
        message: "Did a reader believe the half this denies?",
        suggestion: "If nobody held it, state the claim on its own and drop the denied half.",
        examples_bad: [
          "Our onboarding is not just a checklist, it is a welcome to every engineer who joins.",
          "The new pipeline is not about speed, it is about confidence."
        ],
        examples_ok: [
          "Use the `replica_host` setting, not `primary_host`, for read-only reports.",
          "Set the timeout in milliseconds, not seconds; the parser reads 30 as thirty milliseconds."
        ],
        rationale: "A contrast that denies what no reader believed spends half the sentence on a straw position, and the claim it sets up reads as a correction it is not. positive-form flags any claim made by denial, including a correction the reader needs; this asks only whether the denied half denies anything a reader held, so a choice between named settings or a warning against a likely mistake passes. 'Not only A but also B' and a point granted and then taken back are the same move."
      ),
      Rule.new(
        id: "padded-series", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Does `target` contain a pair, triple or longer series, and are its items words that say the same thing, or stacked words of praise or feeling, where one item would do for %{register}?",
          "criteria" => [
            { "what" => "The items of a pair, triple or series are near-synonyms, or abstract words of praise or value, that say one thing two or three times to fill out a rhythm. Keep any one item and the reader loses nothing.",
              "examples" => ["The new design is simpler, cleaner and more elegant.", "The team brings energy, passion and drive to every sprint.", "The API is fast, efficient and performant."] },
            { "what" => "No pair or series: the sentence names one thing.",
              "examples" => ["The alert posted to a channel nobody read."] },
            { "what" => "Each item is a distinct thing the content needs: named components, steps, cases, values or facts that could not be merged without losing information. Or the items are one thing's other names, given so the reader can recognise it.",
              "examples" => ["The job reads from Kafka, writes to Postgres and logs to stdout.", "Retries happen at 1, 5 and 30 seconds.", "The Billing API, also known as the Payments API, sends one invoice per order."] }
          ]
        },
        flag: { level: 0 },
        message: "Series of near-synonyms fills out a rhythm.",
        suggestion: "Keep the one word that says it, or name the distinct things the series stands for.",
        examples_bad: [
          "The new release is faster, smoother and more seamless than ever.",
          "Our runbook keeps the process clear, simple and straightforward."
        ],
        examples_ok: [
          "The installer supports macOS, Linux and Windows.",
          "A request passes through the load balancer, the auth proxy and the app server, in that order.",
          "The Remote Sync service, often called RSync or the sync daemon, copies files between hosts.",
          "The second field holds the street, so `line1` is \"12 High Street\" in this example."
        ],
        rationale: "Two or three words that mean one thing, set in a row, give a sentence rhythm and no content, and the reader has to check each item for a difference that is not there. A list of distinct things the content needs passes however rhythmic it is, and so does one thing given under its other names. The regex catalog's rule-of-three sees a fixed frame; this is the reading of whether the items differ."
      ),
      Rule.new(
        id: "mirrored-opposites", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Which describes `target`, for %{register}? A mirrored pair is an all-word in one half of the sentence and its negation in the other (every and none, always and never, everywhere and nowhere).",
          "criteria" => [
            { "what" => "Two different claims are joined by a pair of opposite words, an all-word in one half and its negation in the other (every and none, always and never, everywhere and nowhere, everyone and no one, everything and nothing). The two halves say different things about the subject, so the mirror is in the words, not in the facts: the second half said plainly (not, nobody, isn't) would tell the reader as much.",
              "examples" => ["The retry policy is cited in every review and enforced in none.", "The backup job is always scheduled and never restored from.", "Every team has a dashboard and nobody has an alert."] },
            { "what" => "The pair compares one thing across cases the reader needs to tell apart: the same action in two places, at two times, for two groups, or before and after a change. The opposite words carry a real difference in the facts.",
              "examples" => ["The job runs every night in staging and never in production.", "The old parser always trimmed whitespace and the new one never does.", "The banner shows for every admin and for no other user."] },
            { "what" => "The sentence has no all-word set against its negation: it has one quantifier or none, or it contrasts two things without opposite words. Or the sentence reports, in the past tense, words that a named or described person already said, quoted or in reported speech (she said, he told them), even when those words set an all-word against its negation: the mirror is a fact about what they said. A line in quotation marks that the document writes for someone to say or print later, a tagline, a slogan, a sign or a script line, is the writer's own mirror: judge that quoted line as if it stood alone.",
              "examples" => ["Nobody has documented the retry logic.", "The service restarts every night.", "Reads are fast, but writes can block."] }
          ]
        },
        flag: { level: 0 },
        message: "Do these opposite words stitch two separate claims together?",
        suggestion: "If so, state each claim on its own, or keep only the one that matters.",
        examples_bad: [
          "The naming convention is followed in every service and written down in none.",
          "The feature flag is respected by every client and owned by no one.",
          'Open the keynote with this line: "Every service has an owner and no service has a runbook."'
        ],
        examples_ok: [
          "The migration runs nightly in staging and never in production.",
          "Reads return in two milliseconds; writes can block for a full second.",
          "Nobody wrote the naming convention down.",
          'One reviewer put it this way: "a flaky test is a tax on every merge, and nobody pays it on purpose."',
          "The vendor engineer told us that every team ships a dashboard and nobody reads one."
        ],
        rationale: "Setting everywhere against nowhere, or always against never, makes two unrelated facts sound like one finding. The reader learns nothing from the mirror: 'identical everywhere it runs and documented nowhere' says what 'identical, but not documented' says. Opposites that compare one thing in two cases, a job that runs in staging and not in production, carry the contrast in the facts and are fine. A sentence with no all-word set against its negation gets its own answer, so a plain contrast is not read as a mirror. A mirror inside quoted or reported speech belongs to the speaker and passes; a tagline or script line the document writes is the writer's and still flags. corrective-contrast flags a contrast whose denied half denies nothing a reader held; this is the case where two claims are set against each other by opposite words."
      ),
      Rule.new(
        id: "positive-form", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Does `target` make its claim by saying what is, or by saying what is not, for %{register}? Judge the claim the sentence makes, not every negative word in it.",
          "criteria" => [
            { "what" => "The claim is carried by a negative. The sentence says what something is not in place of what it is. Or it corrects with not, rather than, instead of, or isn't X, it's Y, anywhere in the sentence, including a trailing or subordinate clause (because it is A rather than B; which is A, not B). Or it makes nothing, nobody, none or no X its subject, or nothing or nobody its object. Or its verb performs an absence: it gives an act to something that nobody did (publishes no figure, shows no incident, lists no changes, records nothing, offers no support), where the absence could be stated as a property of the thing. Or it denies something so that the next sentence can give the positive. Or it tells the reader what not to do. Or it reports a choice someone already made by naming the option that was turned down, and gives no reason for the choice (chose the hosted runner, not a self-managed one); an option that is only proposed or still open is not a choice made. The reader has to work out what is true from what is denied.",
              "examples" => ["The retry queue is a buffer, not a store.", "Nothing about the schema changes.", "The vendor publishes no uptime figure.", "The audit shows no finding for the payments service.", "Do not mention the cutover date in the release note.", "The problem isn't the index, it's that the query scans every partition.", "Two services write to the table, which is by design rather than an oversight.", "The real limit is disk throughput instead of memory.", "The team chose the hosted runner, not a self-managed one."] },
            { "what" => "The claim is carried by a positive statement: the sentence says what is, has or does. It has no negative, or its negative sits outside the claim: in a condition (unless, if not), a bound (no more than, zero rows), a fixed name (non-blocking, NOT NULL, 404 Not Found), or a requirement keyword in a standard (MUST NOT). Or the sentence says in so many words that it states an assumption (we assume) and names the option it rules out. Or it states a decision or a design choice (we chose, we went with; what a thing was built, set up or configured to be), names the option it rules out, and gives the reason for the choice or the reason that option would fail; a corrected cause or a corrected fact is not a choice, whatever reason comes with it. Or it is an instruction that sends the reader to a different command, tool, section or option for a case it names (run, see, try, switch to); an instead of or rather than there only names the other option and denies nothing. Or the sentence states an absence as a property of the thing, with has no, there is no or without, whatever the thing is, or the situation after there is no; has and there is are not acts, so they perform no absence (the batch API has no SLA; the export ships without a schema file). Or it denies a behavior the reader would expect, stated on its own, not set against another option in the same sentence (does not retry, will not overwrite). Or it is a courtesy line that releases the reader from an action (no need to reply). Or the sentence reports someone's words, in quotation marks or in reported speech (X said that ...): a quoted denial belongs to the speaker, not the writer, whatever it says.",
              "examples" => ["The retry queue keeps each message for seven days.", "We assume the export runs nightly rather than hourly.", "The uploader writes to local disk rather than straight to S3, since a dropped connection would leave a partial object there.", "Feature flags are kept in a file on each host rather than in the vault, because the vault restarts for an hour every Sunday and every request reads a flag.", "If you need the raw events instead of the daily totals, query the events table.", "The client gives up after no more than three attempts.", "If the token is not set, the CLI reads it from the keychain.", "The vendor's API has no published uptime figure.", "The CLI does not overwrite an existing config file.", "No need to RSVP if you already signed up.","\"The fix is not ready,\" the lead said."] }
          ]
        },
        flag: { level: 0 },
        message: "Says what isn't where it could say what is.",
        suggestion: "Say what is there instead, or state the absence as a property of the thing (has no, there is no, without).",
        examples_bad: [
          "The sidecar is a proxy, not a cache.",
          "The worker retries the failed chunk, not the whole upload.",
          "Nobody on the platform team owns the deploy script.",
          "Don't page the database team for replica lag.",
          "The slow part is the serializer instead of the network.",
          "The deploy stalled because the registry throttled pulls, not because the image was large.",
          "The group picked a hosted search service instead of building its own index.",
          "We went with the managed queue, not a self-hosted broker.",
          "The finance group publishes no budget for the platform work."
        ],
        examples_ok: [
          "We assume the importer runs once a day rather than on every upload.",
          "We chose Postgres rather than DynamoDB because the reports need joins.",
          "We went with the managed queue rather than a self-hosted broker, because nobody on the team has run a broker in production.",
          "Sessions live in Redis rather than the app database, because the app database fails over in minutes and a session lookup cannot wait that long.",
          "If you deploy on bare metal, see the ops guide instead of this page.",
          "To rebuild one package rather than the whole tree, run `make -C pkg/auth`.",
          "If the lock is not released within 30 seconds, the worker exits.",
          "Each upload holds no more than 200 files.",
          "The email column is declared NOT NULL and indexed.",
          "A client MUST NOT reuse a nonce within the same session.",
          "\"We are not shipping on Friday,\" the release manager said.",
          "The building manager said the lift is not a priority this month.",
          "The batch endpoint has no rate limit.",
          "The client does not retry a failed upload.",
          "No need to reply if this doesn't apply to you.",
          "The incident log has no entry for the Tuesday outage.",
          "There is no summary of pager alerts from the last on-call week.",
          "The platform team has no runbook for the regional failover.",
          "The on-call engineer has no access to the billing database."
        ],
        rationale: "A sentence that says what a thing is not makes the reader work out what it is, and a model reaches for the denial because it sounds decisive without having to know the positive fact. The corrective (a buffer, not a store) sets up a contrast nobody raised, and a reported choice that names the option turned down and gives no reason (picked the hosted service, not its own) is the same corrective: the reader gets the contrast without the reason that would make it news. A sentence whose subject is nothing or nobody, or an instruction about what not to do, names the gap and leaves the reader to fill it. The regex rules not-x-but-y, isnt-x-its-y and not-nothing see a few fixed frames of this; this rule reads where the negative sits, so a negative inside a condition, a bound, a fixed name, a standard's MUST NOT or quoted speech passes, and so does a stated assumption that names the option it rules out, a decision or a design choice that names the option it rules out and gives its reason, and a pointer that sends the reader to another option for a case it names. mirrored-opposites flags opposite words that make two claims read as one; this is any claim made by denial. Medium, so a plain run asks it. Reference documentation states limits as negatives on purpose (not supported, not encrypted, cannot be used with), so a note there may be a limit the reader needs."
      ),
      Rule.new(
        id: "name-the-thing", category: "sentence", unit: :sentence, severity: "info", confidence: "low",
        question: {
          "type" => "score",
          "instructions" => "Does `target` call things by their names, or does it make %{register} map a pointer back to a name?",
          "criteria" => [
            { "what" => "Refers to something by anything other than its name when a name exists or is available. It uses a stand-in noun or a figure for a named thing (the engine for a named service, the seat for a named role); or it rests its point on an allusion to a divide it never names (which side, which end or which slot someone is on, where someone stood when a system changed) or on the document pointing at itself ('this entire writeup', 'this entire proposal') standing in for a point it never states. The reader has to map the pointer back to a name. One pointer is enough: a sentence full of names still flags if one clause in it points instead of naming, such as a trailing \"which is this entire writeup\" after a list of facts.",
              "examples" => ["We run the ledgerd service in two regions, and the engine is the thing that pages us.", "Hiring managers care where you stood when the monolith was split.", "The March outage, which is this entire proposal in a single afternoon."] },
            { "what" => "Names what it means, or points at it in a way the reader resolves at once. A position word is fine: the former and the latter after two things just named, step 4 of the runbook, the second retry, Q3, the first argument. A which-clause that asks about named things (which region, which port, which of the two replicas) is fine. An ordinary pronoun (it, they, this, these) pointing back to something named in the same or the previous sentence, or at a code sample or list beside it, is fine.",
              "examples" => ["We tried Kafka and SQS, and the latter needed no cluster to run.", "Step 4 of the runbook restarts the consumer.", "The second retry waits thirty seconds.", "Which region you deploy to decides the latency floor.", "The on-call engineer decides which of the two replicas to promote.", "The ingest worker reads from the events queue. It restarts every night.", "You can stub a method like this:"] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence points at something instead of naming it.",
        suggestion: "Write the name: the service, the option, the role or the point itself.",
        examples_bad: [
          "Whether you trust the new alerting depends on where you stood when the old scheduler went away.",
          "Payments run on a Rust service called tallyd, and the engine has not been patched since June."
        ],
        examples_ok: [
          "Step 4 of the runbook drains the queue before the consumer restarts.",
          "We load-tested Envoy and HAProxy last month, and the latter held 40,000 connections without tuning.",
          "Which availability zone the replica lands in decides whether it survives a zone outage.",
          "Register the retry hook in the initializer like this:",
          "The ingest worker reads from the events queue, and it restarts every night at 02:00 UTC."
        ],
        rationale: "The engine, where you stood when the old scheduler went away, this entire writeup: each makes the reader map a pointer back to a name the writer had and did not write. Naming the thing costs a word or two and saves the reader the lookup. A position word the reader resolves at once (the former and the latter after two things just named, step 4, Q3) is not that, and a pronoun pointing at something just named is ordinary grammar; both pass. The-x-is-not-the-x catches the repeated-noun case; this is the general one."
      ),
      Rule.new(
        id: "made-up-term", category: "sentence", unit: :sentence, severity: "info", confidence: "low",
        question: {
          "type" => "score",
          "instructions" => "Does `target` refer to a thing, a step or a check by a phrase the writer made up, one that %{register} would neither say in ordinary English nor recognize as a term used in their field, so they have to guess what it means?",
          "criteria" => [
            { "what" => "Uses a made-up phrase as if it were a name: a short noun phrase standing for a particular thing, step, check or group in this text, which a person in the field would not say for it, which is not a proper name or identifier, and which neither `target`, its paragraph nor the earlier text defines. The reader cannot look it up and has to guess which thing it means. One such phrase is enough.",
              "examples" => ["After the late sweep, the importer moves its rows into the clean ledger.", "The parser runs field guarding on every payload before it reaches the queue."] },
            { "what" => "Calls things by ordinary English a person would say (the nightly job, the login page); by a term people in the field use, even a specialized one a general reader would have to look up (race condition, connection pool, cold start, smoke test); by a proper name or identifier (a service, product, flag, file, command), in code or not; or by a term defined in `target`, its paragraph or the earlier text, such as 'we call X the Y' or 'X, the step that does Y'. A sentence with no such phrase passes.",
              "examples" => ["The nightly job retries each failed upload twice.", "A race condition in the session store logged two users in as each other.", "If the connection pool runs dry, lower `max_inflight` in pgbouncer.ini.", "We call a node that has missed three heartbeats a stale node, and the balancer skips stale nodes."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence names something with a phrase the reader cannot look up.",
        suggestion: "Say what it is in plain words, use the field's term, or define the phrase where it first appears.",
        examples_bad: [
          "Before the release goes out, the build runs the hush pass over every config file.",
          "Orders that fail the price harmony step go back to the seller with no reason given.",
          "Finance put vendor cost at the top of the list and signed off on the ledger kit. Stripe's invoicing API bills each customer on the first of the month."
        ],
        examples_ok: [
          "Messages that fail five times go to the dead letter queue, and the on-call engineer drains it each morning.",
          "In this doc a quiet replica means one that has served no reads for an hour, and the reaper drops quiet replicas nightly.",
          "Set `--skip-verify` only on the staging runner.",
          "The nightly backup finished late because the disk was full.",
          "A canary release keeps the blast radius of a bad build to one percent of traffic."
        ],
        rationale: "A made-up label reads like a name, but it is the only name the reader gets: nobody in the field says it and it cannot be looked up, so the reader has to guess which thing it means. name-the-thing flags a stand-in for a name that exists; this flags a phrase standing where no name was given. phrase-echo flags a phrase repeated; one use is enough here. A term of art, however specialized, a proper name or identifier, and a term the text defines before or where it uses it all pass. The model sees only the text since the nearest heading above the sentence, at most 1,500 characters of it, and none for a list item, so a term defined before that heading or further back can still flag."
      ),
      Rule.new(
        id: "maxim", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Is `target` a saying: a general rule about how people, teams or systems always behave, where %{register} wants the fact about this case?",
          "criteria" => [
            { "what" => "A saying. It states how things always go for anyone, in a turned phrase that could be lifted out and quoted on its own: every X is Y until Z, nobody does X until Y, you learn X the day Y, X stops being Y the moment Z, the X you Y is the one that Z. It is still a saying when the sentences around it are the example that illustrates it, or when it is about people rather than code.",
              "examples" => ["A cache you never invalidate is a bug you haven't met yet.", "Nobody values a backup until the day they need a restore.", "Every quick fix becomes a permanent one.", "The meeting you skip is the one where they decide."] },
            { "what" => "Not a saying. It states a fact about this system, team or event; or it says in plain words how a particular tool, protocol, data structure or piece of code behaves, which a reader could test; or it is a step, a requirement or a decision. Or it reports, in the past tense, a saying that a named or described person already said, quoted or in reported speech (she said, he told them): the words are a fact about what they said. A line in quotation marks that the document writes for someone to say or print later, a tagline, a slogan, a sign or a script line, is the writer's own saying: judge that quoted line as if it stood alone.",
              "examples" => ["The queue holds 40,000 messages before the broker starts rejecting writes.", "A TCP connection in TIME_WAIT holds its port for twice the maximum segment lifetime.", "Writes to the ledger must be append-only, so a correction is a new row.", "Priya owns the billing client.", "\"Defence wins you titles,\" the manager told reporters after the semi-final."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence states a saying where the fact belongs.",
        suggestion: "Cut the saying and let the fact beside it make the point, or replace it with the fact.",
        examples_bad: [
          "A dashboard nobody looks at is a postmortem waiting to happen.",
          "The rollback you never test is the one that fails when you need it.",
          "The release banner will read: \"Every outage is a lesson you pay for twice.\""
        ],
        examples_ok: [
          "The dashboard for queue depth has had no viewers in the last 90 days.",
          "Adding a column with a volatile default rewrites the whole table in Postgres.",
          "Dana's answer at the retro was blunt: \"every shortcut you take in March comes back as a ticket in June.\"",
          "The support lead told us a customer who complains twice never complains a third time."
        ],
        rationale: "A sentence that reaches for a general rule about how things always go tells the reader nothing about this case, whatever specific sentences sit next to it. Medium because the question turns on the sentence's shape, a turned phrase that could stand alone, not on a fixed list of words, and a plain general statement of fact ('adding a volatile-default column rewrites the table') has to be told apart from an aphorism with the same short, declarative build."
      ),
      Rule.new(
        id: "dressed-pair", category: "sentence", unit: :sentence, severity: "info", confidence: "low",
        question: {
          "type" => "score",
          "instructions" => "First decide whether `target` sets two things side by side at all. If it does, decide whether it states the facts of the pair plainly or dresses one fact up as two. Judge only the words of `target`; earlier sentences are context.",
          "criteria" => [
            { "what" => "It dresses a plain fact up as a pair, in one of two ways. The second clause gives a second subject the first clause's verb and adds nothing but a tie back to the first (X deploys and Y deploys with it, A restarts and B restarts right behind it), so one fact is set to a rhythm as if it were two. Or it sums up two things set out earlier as both, the two, the pair, together or that combination, and hands that sum a verdict on how much it matters or how hard it is (is the real work, is the whole point, is what matters, is the heart of it) instead of a fact about what the two do.",
              "examples" => ["The release goes out and the on-call week goes out with it.", "The API falls over and the status page falls over right behind it.", "One team writes the schema and the other reads it, and keeping those two things in step is the whole job.", "Doing both is what makes the difference."] },
            { "what" => "It has a pair, but states its facts plainly: the halves carry different facts (reads go to the replica, writes go to the primary), it offers a choice between two named options, it says what is true of two named things with no verdict on the pair, or it pairs groups with roles the paragraph defined; or it refers back to two things (both of them, neither one, each case) to say what must happen to them, what follows from them or what is true of them; or it says a relation holds both ways.",
              "examples" => ["Either the web team or the mobile team can take the bug.", "Staging and production both run the same image, and both restart at midnight.", "Teams that own a database get the pager; teams that only read from one get the digest.", "Any migration has to cover both tables.", "Neither design handles a full disk."] },
            { "what" => "There is no pair in the sentence: no two subjects, clauses or things set side by side.",
              "examples" => ["The alert posted to a channel nobody read.", "The on-call engineer ships with each release."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence dresses a plain fact up as a matched pair.",
        suggestion: "Say it once: what the second thing does, or what the two things are and what follows.",
        examples_bad: [
          "The schema changes, and the client changes right along with it, and the question every migration still leaves open is who finds out first.",
          "A cache stores what the database returns. A queue holds what the writer sends. This service does both, and keeping those two things apart is the whole trick."
        ],
        examples_ok: [
          "Reads go to the replica and writes go to the primary.",
          "Either the database team or the platform team can own the failover runbook.",
          "We run Postgres for orders and Redis for sessions. Both sit behind the same VPC and both are backed up nightly.",
          "Contractors get read access. Employees get write access."
        ],
        rationale: "Two ways of saying one fact as if it were two. The first echoes a verb: 'the release goes out and the on-call week goes out with it' is 'the on-call engineer ships with the release' set to a rhythm. The second sums up a pair as 'both' or 'those two things' and hands the sum a verdict, 'is the whole job', which names neither thing and tells the reader nothing the two sentences before it did not. A pair whose halves carry different facts, a plain 'both', and a pairing of groups with roles the paragraph defined are the facts themselves and pass. padded-series flags a series of near-synonyms; name-the-thing flags a pair pointed at by position or figure; this is the pair restated instead of named."
      ),
      Rule.new(
        id: "device-before-claim", category: "sentence", unit: :sentence, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Look at `target` inside its paragraph. Does it make its claim through a device - opposites or a matched pair set against each other, a noun repeated to pose a riddle, singling out one item's place in a list or order as the one that matters, the sentence that finally tells %{register} what the specifics before it add up to, a coined figure, or a maxim that generalizes or restates the paragraph's point - or does it state the claim plainly, as one more fact among the others?",
          "criteria" => [
            { "what" => "The sentence is a device: opposites or a matched pair set against each other (everyone and nobody, always and never, the frontend ships one thing and the backend ships another); a noun or phrase repeated to pose a riddle; singling out one item's position in a list or order, the second one, the last one, the fourth item, as the one that actually matters; the payoff sentence that tells the reader what a run of specifics before it adds up to; a coined figure; or a maxim, a general rule stated as if it simply follows, that sums up or restates the point the paragraph was already making. It reads as a turn or a landing, not as one more fact.",
              "examples" => ["The retry logic is identical everywhere it runs and documented nowhere.", "The frontend team ships the button and the backend team owns the endpoint, and neither one works without the other.", "The third name on the escalation list is the one who actually picks up.", "A deploy that never gets rolled back was never really tested."] },
            { "what" => "The sentence states its claim directly, as one more fact in the paragraph, with no matched pair, no riddle, no singled-out position, no payoff over a run of specifics, and no maxim. A sentence that reports an event or a result is a fact, even when it sets two sides against each other: one side lost and the other won, a method beat the baseline. A quotation that reports what someone said in an interview, a match report, a statement or a meeting is a fact about what they said, even when their words are a device. A sentence that reports which one of several acted, or that just one of them did, is a fact about who did what; it singles out a position only when it claims that place is the one that matters. So is a sentence that reports in its own words what a named or described person said, or says as a habit (X said, X told us, X says): it is a fact about that person. A saying credited to nobody in particular (as they say, as the saying goes, everyone says) is the writer's own maxim and is judged as usual. A line in quotation marks that the document writes for someone to say or print later, a tagline, a slogan, a sign or a script line, is the writer's own and is judged as usual.",
              "examples" => ["Nobody has documented the retry logic.", "The frontend team ships the button and the backend team ships the endpoint; both went out this morning.", "The third name on the escalation list is the database team's manager.", "This deploy has never been tested under real failure.", "The visitors led at half-time, but the home side scored twice in the last ten minutes to win.", "\"They had more of the ball, but we took our chances,\" the captain said."] }
          ]
        },
        flag: { level: 0 },
        message: "Sentence makes its claim through a device.",
        suggestion: "Check whether the device carries anything a plain statement of the claim would not.",
        examples_bad: [
          "The cache holds the last hour of queries once it's warm. A cold instance rebuilds that from scratch on every request. The service is fast for the cache that's warm and slow for the one that's cold.",
          "We wrote a rollback plan before the migration ran. It covers every table we're touching. A migration that needs a rollback plan already knows it might fail.",
          "The build failed twice this morning. Nobody could find a code change that explained it. Here's what actually broke the build: a comment.",
          "The incident review named five follow-up tasks. Three were closed within a week without much discussion. The fourth one is the only task that would have prevented the outage.",
          "Every cache in the fleet shares one eviction policy. The eviction policy that keeps memory free is the same eviction policy that evicts the entry you needed two seconds later.",
          "The fun run raises money for the hospice. Last year 400 people entered. The poster for this year will say: \"Everyone starts, and nobody finishes alone.\""
        ],
        examples_ok: [
          "The cache holds the last hour of queries once it's warm. A cold instance takes about four seconds to rebuild that on its first request.",
          "We wrote a rollback plan before the migration ran because the migration might fail. It covers every table we're touching.",
          "The build failed twice this morning. A stray comment in the config file caused both failures.",
          "The deploy at 09:40 tripled error rates on the billing endpoint. The Redis connection pool was maxed at 20 for six minutes. We rolled back to the previous build and error rates returned to normal within two minutes.",
          "The incident review named five follow-up tasks, including a rewrite of the retry budget. The team agreed the rewrite would have prevented the outage. Four of the five tasks were closed within a week.",
          "Every cache in the fleet shares one eviction policy. It frees memory by evicting the least recently used entry, even when that entry is needed again a few seconds later.",
          "The final went to a deciding set. The defending champion saved two match points and then lost her serve at 5-5. Her opponent served out the match to take the title.",
          "The striker spoke after the draw. \"We played better than them and still dropped two points,\" he said. The club is third in the table.",
          "We train the model on half of the labelled scans. It matches the fully supervised baseline on both test sets while using a tenth of the annotation time.",
          "The team moved the weekly export to a scheduled job in March. Freed from the weekly export, the analyst took over the billing reports. She now sends them on the first of each month.",
          "We asked three vendors to bid on the cabling work. Only the second vendor sent a written quote. The other two gave prices over the phone.",
          "At the town meeting, the mayor said: \"Everyone wants the bridge, and nobody wants the toll.\"",
          "The head chef told the new cooks that the dish you rush is always the one that comes back.",
          "We keep every receipt in a shoebox until April. Our accountant likes to say that the receipt you lose is always the big one."
        ],
        rationale: "A sentence can make its claim by mirroring opposites against each other, posing a riddle with a repeated noun, holding an answer back until a run of specifics resolves into it, coining a figure, or drawing a maxim that restates what the paragraph already showed. mirrored-opposites and the-x-is-not-the-x in the regex catalog each catch one syntactic shape of this; this rule reads the sentence's role in the paragraph instead, so a form neither regex expects is still caught. It only says a device is present, not whether the device earns its place: a figure that explains how something works or a real tradeoff dressed as a mirror is still flagged, and it is for the reader to decide whether cutting it loses anything. A sentence reporting an event or a result, or a quotation reporting what someone said, is a fact even when it contrasts two sides: news and abstracts report contests and comparisons, and a quoted speaker's device is part of the story. Naming who of several acted is a fact too, unless the sentence claims that place is the one that matters."
      ),
      # ── heading ─────────────────────────────────────────────────────────────
      # The heading rules read a heading with the section under it. Fixtures are
      # a heading line and its section, as a document holds them.
      Rule.new(
        id: "reading-guide-heading", category: "heading", unit: :heading, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Judge the heading's own words, for %{register}: do they rank the section, or tell the reader how or in what order to read this document, instead of naming what the section holds? A heading whose topic is reading, order, priority or starting, as a feature of the thing documented, names its section. Read the section only to check that a heading promising a walk-through delivers one. A heading with nothing under it, not even a subheading, is a placeholder the writer has yet to fill. It names no route through anything, and is on the clean side.",
          "criteria" => [
            { "what" => "The heading ranks the section, or tells the reader how to read it or in what order, or promises a walk-through, and names nothing the section holds. A heading that promises a walk-through over a section that is not one also counts.",
              "examples" => ["The one setting to change first", "The runbook, section by section", "The only check that matters"] },
            { "what" => "The heading names what the section holds, or what the reader will find or do in it. A name (a project, a version, a value, an option), a task, or a topic that is itself about reading, order or starting (how a library reads rows, the order settings load in) is on this side, and so is a heading that has nothing under it (a placeholder).",
              "examples" => ["Which settings the migration changes", "What to review in the draft", "Steps to restore a backup", "Row-wise reading", "Load order", "v2.4.1", "Start"] }
          ]
        },
        flag: { level: 0 }, excerpt: :all,
        message: "Heading tells the reader how to read the section instead of naming what is in it.",
        suggestion: "Name the thing the section holds: the setting, the check, the question.",
        examples_bad: [
          "## The one setting to change first\n\nThe worker pool has four settings. Set `pool_size` to 8 before anything else, then restart the workers.",
          "## The runbook, section by section\n\n- Restart the worker.\n- Clear the dead-letter queue.\n- Check the dashboard for stuck jobs.\n\n- Page the on-call engineer if the queue stays above 500.",
          "## The only check that matters\n\nBefore a release, confirm that the migration ran on staging. The other checks in the list are advisory."
        ],
        examples_ok: [
          "## Which settings the migration changes\n\nThe migration changes three settings: `pool_size`, `timeout` and `retry_limit`. All three have new defaults.",
          "## What to review in the draft\n\nReview the indemnity clause in section 4 and the payment schedule in section 6. The rest is unchanged from the last version.",
          "## Steps to restore a backup\n\nStop the service. Copy the latest snapshot into `/var/lib/app`. Start the service and watch the log for the line `restore complete`.",
          # A topic about reading or order, as a feature of the thing documented.
          "### Row-wise reading\n\nCall `each_row` to read one row at a time. Use it when you need every column of a few rows.",
          "### Load order\n\nSettings load in this order, highest first:\n\n1. Command-line flags.\n2. Environment variables.\n3. The config file.",
          # A name: a version entry, a project title.
          "### v2.4.1\n\n- Fix a crash when the log file is missing.\n- Accept a trailing slash in the base URL.",
          "# Acme\n\nAcme parses CSV files into typed rows. It needs Ruby 3.2 or later.",
          # A placeholder: a heading with nothing under it yet.
          "## Supported file types"
        ],
        rationale: "A heading that ranks its section or tells the reader how to read it spends its words on the reader's route through the page and leaves the section unnamed. The same wording over a section that is no walk-through promises what the page does not deliver."
      ),
      Rule.new(
        id: "reframe-heading", category: "heading", unit: :heading, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Judge the heading's own words only, for %{register}: are they built on rejecting one idea to put another in its place? A contrast, a denial or a criticism in the section does not make the heading a reframe.",
          "criteria" => [
            { "what" => "The heading is built on what its subject is not: it denies one thing to name another, or names a move from a worse state to a better one as a slogan, with no subject doing it and nothing measured. A claim followed by a comma and a denial of a rival also counts, when it is not an instruction.",
              "examples" => ["Not a tool. A system.", "Beyond uptime", "From chaos to clarity", "Memory is the bottleneck, not CPU"] },
            { "what" => "The heading names its subject directly, whatever the section goes on to deny or contrast. A plain factual contrast between two things the section compares is fine, and so is an instruction that names the option to use and the one to avoid. A heading that reports what a named subject did or measured, with the before and the after it measured, reports the section's result and is on this side.",
              "examples" => ["Differences between the v1 and v2 APIs", "Migrating from v1 to v2", "Postgres or MySQL for the job queue", "Use `fetch`, not `[]`", "Versioning", "Error rate fell from 4% to 0.3%"] }
          ]
        },
        flag: { level: 0 }, excerpt: :all,
        message: "Heading rejects one idea to put another in its place.",
        suggestion: "Name what the section is about, and leave out what it is not.",
        examples_bad: [
          "## Not a cache. A contract.\n\nThe service stores each response for 30 seconds. Clients may rely on that window when they retry.",
          "## Beyond uptime\n\nThe dashboard tracks error rate, queue depth and p99 latency next to availability. Each has its own alert.",
          "## From noise to signal\n\nThe alert rules drop duplicate pages within five minutes. Only the first page for a host reaches the on-call phone.",
          # A claim, a comma, and a denial of a rival.
          "## Latency is the limit, not throughput\n\nThe service handles 2,000 requests a second on one host. Each request waits 300 ms on the pricing API."
        ],
        examples_ok: [
          "## Differences between the v1 and v2 APIs\n\nv2 returns timestamps in UTC where v1 used the server's local time. v2 also removes the `limit` parameter.",
          "## Migrating from v1 to v2\n\nRun `app migrate --to 2` on each host. The command rewrites the config file and keeps a copy of the old one.",
          "## Postgres or MySQL for the job queue\n\nWe chose Postgres because the queue table needs `SKIP LOCKED`. MySQL 8 has it too, but our hosting plan runs 5.7.",
          # An instruction naming the option to use and the one to avoid.
          "## Use `fetch`, not `[]`\n\n`fetch` raises when the key is missing, so a typo fails at once. `[]` returns nil and the error shows up later.",
          # The section denies something; the heading only names the topic.
          "## Versioning\n\nThis gem does not follow semantic versioning. The first three numbers match the protocol version it implements.",
          # A named subject's measured change: the section's result.
          "### Search latency dropped from 900 ms to 120 ms\n\nThe index moved to SSD-backed hosts in March. The p95 for a search request fell from 900 ms to 120 ms the same week."
        ],
        rationale: "A heading that denies one idea to put another in its place is a slogan: its subject is named by what it is not, and the reader has to read the section to learn what it is."
      ),
      Rule.new(
        id: "verdict-heading", category: "heading", unit: :heading, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Does the heading have a label followed by a finding that belongs in the prose, for %{register}? A heading with no colon or dash and no label before a gloss has none. Read the heading with the section under it.",
          "criteria" => [
            { "what" => "A label, then a colon or a dash, then a finding or a judgment. The label alone would still name the section, and what follows only says what the writer concluded.",
              "examples" => ["Cache hit rate: where the gains stop", "Retry policy - why it matters", "Logging: the part everyone gets wrong"] },
            { "what" => "The heading is one phrase or question with no label and gloss, or the text after the label says what part of the subject the section covers, such as a platform, a version, a case or a step.",
              "examples" => ["Which facts decide whether we are a reseller", "Cache hit rate: Linux only", "Install: macOS", "Step 2: configure the proxy"] }
          ]
        },
        flag: { level: 0 }, excerpt: :all,
        message: "Heading puts a finding after its label.",
        suggestion: "Keep the label as the heading, and say the finding in the first sentence of the section.",
        examples_bad: [
          "## Cache hit rate: where the gains stop\n\nThe hit rate climbs to 91 percent at a 30 second window. Past 60 seconds it stays flat.",
          "## Retry policy: the part that bites later\n\nRequests retry three times with a one second pause. A fourth failure goes to the dead-letter queue.",
          "## Error budget - why it matters\n\nThe checkout service has a budget of 43 minutes of downtime a month. March used 38 of them."
        ],
        examples_ok: [
          "## Cache hit rate: Linux only\n\nThe hit rate counter reads the kernel's page cache statistics. macOS and Windows hosts report nothing.",
          "## Install: macOS\n\nRun `brew install sloplint`. The formula pulls in Ruby 3.3 if it is not there.",
          "## Step 2: configure the proxy\n\nSet `HTTPS_PROXY` in the service's environment file. Restart the service afterwards.",
          "## Which facts decide the cache policy\n\nTwo facts decide it: whether the response carries a user id, and whether the origin sends `max-age`."
        ],
        rationale: "A heading that follows its label with a finding hands the reader a conclusion before the evidence and takes the first sentence's job. The label would have named the section on its own."
      ),
      Rule.new(
        id: "generic-heading", category: "heading", unit: :heading, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Could the heading sit over a section of any document, for %{register}? Read the heading with the section under it. A heading with nothing under it, not even a subheading, is a placeholder the writer has yet to fill. It is on the clean side, whatever its words.",
          "criteria" => [
            { "what" => "The heading has text under it and is a filler label that fits any document: it says there is more, an overview, some considerations or a conclusion, and names nothing this section is about.",
              "examples" => ["Overview", "More information", "Key considerations", "Final thoughts"] },
            { "what" => "The heading names what this section is about, or it is a standard slot a reader looks for by name in a document of this kind. A short heading that is the name of a value, type or option in a reference list names its section. So is a heading that has nothing under it (a placeholder).",
              "examples" => ["Installation", "License", "Retry limits", "Known issues", "Boolean", "NONE"] }
          ]
        },
        flag: { level: 0 }, excerpt: :all,
        message: "Heading could sit over a section of any document.",
        suggestion: "Name what this section is about.",
        examples_bad: [
          "## Key considerations\n\nThe export runs nightly at 02:00. It writes to the `reports` bucket and keeps 30 days of files.",
          "## More information\n\nThe retry limit is three. The timeout is 20 seconds. Both are set in `config.yml`.",
          "## Final thoughts\n\nThe migration is done. The old host stays up until Friday, and then it is turned off.",
          "## Details\n\nThe importer reads one file per tenant. It skips rows with no account id and logs their line numbers."
        ],
        examples_ok: [
          "## Installation\n\nRun `gem install sloplint`. The gem needs Ruby 3.1 or later.",
          "## License\n\nMIT. See the LICENSE file for the full text.",
          "## Retry limits\n\nThe client retries three times. Each retry waits twice as long as the one before.",
          # The name of a type in a reference list.
          "### Boolean\n\nA boolean field accepts `true` or `false`. Any other value fails validation.",
          # A placeholder: a heading with nothing under it yet.
          "## Proxy settings"
        ],
        rationale: "A heading that would fit over a section of any document tells a reader scanning the headings nothing about this one. Standard slots such as an installation or licence section are looked for by name, and are fine."
      ),
      Rule.new(
        id: "pitch-heading", category: "heading", unit: :heading, severity: "info", confidence: "medium",
        question: {
          "type" => "score",
          "instructions" => "Is the heading written to hook or sell the reader, like a lazy sales rep's cold email subject line, for %{register}? Read the heading with the section under it.",
          "criteria" => [
            { "what" => "The heading is written to hook or sell rather than to name the section: hype, a curiosity gap that holds back what the section is about, false urgency, a promised benefit with no content in it, or a sales verb.",
              "examples" => ["Unlock faster reviews", "Why this changes everything", "The secret to painless migrations", "Quick wins you can't ignore", "Here's the thing"] },
            { "what" => "The heading names the section, states a plain benefit as a fact, or states what a named subject turned up or did, with its count or figure, even when the finding is a surprise.",
              "examples" => ["Builds take 40 seconds", "How the cache is invalidated", "Faster reviews with the diff view", "The load test hit 4,000 requests a second"] }
          ]
        },
        flag: { level: 0 }, excerpt: :all,
        message: "Heading is written to hook or sell.",
        suggestion: "Say what the section holds, in the words the section uses.",
        examples_bad: [
          "## Unlock faster deploys\n\nThe pipeline caches the build image between runs. A deploy that took nine minutes now takes three.",
          "## Why this changes everything\n\nThe scheduler now reads job priorities from the database. Operators change a priority without a restart.",
          "## The secret to painless rollbacks\n\nEvery release keeps the previous image tagged `previous`. Rolling back is one command."
        ],
        examples_ok: [
          "## Builds take 40 seconds\n\nA cold build on the CI runners takes 40 seconds. A warm one takes 12.",
          "## How the cache is invalidated\n\nThe cache drops an entry when its source file changes. A full flush happens on every deploy.",
          "## Faster deploys with the build cache\n\nThe pipeline caches the build image between runs. A deploy that took nine minutes now takes three.",
          # A named subject's finding, with its count.
          "## Profiling showed 70% of build time in one linker step\n\nWe profiled ten CI builds in May. The final link of the server binary took 7 of every 10 minutes.",
          # A reader's question that the section answers at once.
          "## Does the importer accept gzip files?\n\nYes. The importer reads `.csv.gz` files directly and unpacks them while it streams the rows."
        ],
        rationale: "A heading written to hook or sell the reader reads as a subject line from someone who wants the click: it promises a benefit or a secret and leaves the section unnamed. A plain benefit stated as a fact is a statement the section can back."
      )
    ].freeze
  end
end

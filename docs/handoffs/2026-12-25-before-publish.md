# A post asks before it goes live

- **Done**: branch `feat/a-publish-may-be-refused`, two commits: the property tests' generators, and
  `blog:post:before_publish`. The pull request waits for the owner's push.
- **The event**: `resources/__changes/publish_lifecycle.ex` asks in a `before_action`, so every way a post goes live passes it once.
  It refuses when a plugin raises or cannot run (hard rule 26).
- **The schedule**: `workers/publish_scheduled_worker.ex` publishes post by post. A refused one is unpublished and
  `notifiers/post_held_back.ex` says why, once. Any other error leaves the post scheduled for the next minute.
- **A bulk publish** of a caller rolls its whole batch back on one refusal, which is Ash's default
  (`rollback_on_error?: true`): a caller that wants the others published sets it to `false`.
- **Checks**: the tests of the change, Credo, Credence and ExDNA pass; the two property files passed 31 runs in a row. `mix ci` was not
  run: the owner's Mac is kept free of full suites, so the pull request's CI is the gate.
- **Files for agents**: usage rules, `docs/agents/events-and-plugins.md`, index and changelog updated. Not needed: skill, shapes (no new
  shape), glossary (no new word), ADR (hard rule 26 decided it), friction, todo.
- **Guessed**: nothing.
- **Next**: Mishka Automation reads the event, so a workflow can answer it (mishka_automation#146).
- **Questions for the owner**: none.

# Mishka Blog usage rules

For who builds on Mishka Blog inside a Mishka CMS: a host, a plugin or another extension.
It keeps a site's posts, their collections (called categories on the site), tags, bloggers, teams, comments, ratings, bookmarks,
follows and views, serves the site's feeds, and brings the page components and sample pages a visitor reads them on. Its Ash domain is
`MishkaBlog`.

## Rules

- Reach it through the actions of its resources and the events below; never write its tables, and never set a status
  yourself: `:publish`, `:unpublish` and `:schedule` move a post, `:approve`, `:flag` and `:mark_spam` a comment.
- Name the site: an action runs with `tenant: site_id` and the acting user as `actor`. Only a master, a user with no site, runs a
  `master_` twin with no tenant.
- `admin:dashboard:blog:post` is for posts, collections, tags, bloggers, teams and analytics, `admin:dashboard:blog:comment` for comments and
  their votes, and `admin:dashboard:blog:publish` lets a blogger publish whose profile may not. The admin JSON:API has the same three
  under `admin:api:blog:`.
- A visitor reads through the `public_` actions and `:feed`, with the visitor as `actor`: they leave out what is not published and what
  the reader may not open.
- A plugin's payload may hold personal data: keep it out of logs.

## More

- [usage-rules/events.md](usage-rules/events.md): every event and what a plugin is handed.
- [usage-rules/settings.md](usage-rules/settings.md): the settings.
- [usage-rules/api.md](usage-rules/api.md): components, public functions, routes.

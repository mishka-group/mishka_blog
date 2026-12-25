# Settings

They stand on the CMS's Settings page, on the tab Blog. Code reads one with `MishkaCmsCore.Settings.get/3`. "Both" is a value for the
whole CMS that a site may set for itself.

| Key | Type | Default | For | What it changes |
|---|---|---|---|---|
| `blog.feeds.enabled` | boolean | true | both | whether the site serves its RSS, Atom and JSON feeds |
| `blog.feeds.items` | integer, 1 to 100 | 20 | both | how many posts a feed holds |
| `blog.feeds.full_content` | boolean | true | both | whether a feed holds the whole post |
| `blog.views.retention_days` | integer, 1 to 3650 | 730 | the whole CMS | how long a day's views are kept |
| `blog.post_address` | `slug` or `category` | `slug` | a site | whether a post is read at `/blog/<post>` or `/blog/<category>/<post>`; saving it moves the post page |
| `MishkaCmsCore.Notify.setting_key("blog:post:published")` | boolean | true | both | whether the site's blog admins are told that a post is out; each person has a switch of their own |
| `dashboard.widget.<widget>.count` | integer | 3 to 5 | a person | how many rows a card of the overview shows: `blog-recent-posts`, `blog-drafts-scheduled`, `blog-comments-moderation`, `blog-top-posts`, `blog-bloggers` |
| `mishka_blog.active` | boolean | true | a site | whether the blog is on for the site; off hides its menu and stops its pages |
| `mishka_blog.installed` | string | | a site | the version the site was set up with; written by the installer |

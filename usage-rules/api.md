# Components, functions and routes

## Components

The kit `mishka_blog` holds seventeen, installed as rows of the site. `MishkaBlog.Kit` says what each does.

- **Blocks**, which read what they show: `blog-post-list`, `blog-featured-posts`, `blog-post-search`, `blog-tag-cloud`,
  `blog-post-detail`, `blog-category-list`, `blog-post-comments`, `blog-related-posts`, `blog-author-profile`, `blog-team-profile`,
  `blog-people`.
- **Pieces**, which draw what they are given: `blog-post-card`, `blog-post-meta`, `blog-term-row`, `blog-pager`, `blog-notice`,
  `blog-profile-card`.

A page that shows one record names its kind in its `extra`: `blog:post`, `blog:category`, `blog:tag`, `blog:author`, `blog:team`. Such a page is
found by that name and never by its path, which the site's owner may change.

## Functions

| Function | What it does |
|---|---|
| `MishkaBlog.Provision.ensure!/3` | gives a site what the blog ships and it is missing |
| `MishkaBlog.Provision.ensure_pages!/3` | the same, with only the sample pages you name, each at the path you name |
| `MishkaBlog.Address.of/3` | the path a post, a category, a tag, a blogger or a team is read at on its site |
| `MishkaBlog.Feeds.path/4` | the address of a feed |

Everything else is an action of a resource of `MishkaBlog`, or one of its code interfaces.

## Routes

| Route | What |
|---|---|
| `/admin/dashboard/blog`, and `/posts`, `/collections`, `/tags`, `/bloggers`, `/comments`, `/teams`, `/analytics` under it | the admin pages |
| `/feed`, `/feed.rss`, `/feed/atom`, `/feed.json` | the site's newest posts; also under a language, `/ar/feed` |
| `/feed/category/<slug>`, `/feed/tag/<slug>`, `/feed/author/<slug>`, each with `/atom` or `/json` after it | the newest posts of one of them |
| `/api/json/v1/master/admin/mishka-blog/…`, `/api/json/v1/tenant/admin/mishka-blog/…` | the admin JSON:API, for a master and for a site's admin |
| `/api/json/v1/user/mishka-blog/…` | the JSON:API of a reader |

The pages a visitor reads are pages of the site and no routes: `MishkaBlog.Provision` writes nine of them.

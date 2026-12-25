---
name: verify
description: See a change to Mishka Blog working as a visitor, a site admin or a master would, in a running CMS. Use it after a change to a page, a component, an action, a permission or a plugin and before saying it works, or when someone asks to run, try, check or show it.
---

# See it work

A green suite says the code does what its tests ask. This says a person can use it. Test data only.

## 1. A CMS with Mishka Blog in it

Mishka Blog has no app of its own: it runs inside [Mishka CMS](https://github.com/mishka-group/mishka_cms). When a
CMS that loads this checkout is running already, and is yours to use, go to step 2. Otherwise:

1. Link this repo, and each Mishka repo you change, into `mishka_cms/__extensions/`.
2. The host has the lines of Mishka Blog already (`docs/agents/extension-wiring.md`, "In the host").
3. In `mishka_cms`, with a database name and a port nobody else uses:

```bash
export DB_NAME=<a name of your own> PORT=<a free port>
mix deps.get && mix assets.setup
mix dev_reset                        # drops and remakes $DB_NAME, never on a database somebody uses
mix copy_js_assets
mix run priv/repo/dev_seeds.exs
mix phx.server
```

4. Open `/admin/dashboard/blog` and press the set-up button for a site.

## 2. Sign in

| Who | Where |
|---|---|
| owner of a site | `http://localhost:<port>/auth` |
| somebody with no permission | the site's `/auth` |
| a master | `http://localhost:<port>/auth?master_user=true` |

Their accounts and password are those of the dev seed, `mishka_cms_core/lib/mishka_cms_core/dev/generator.ex`. Write the
password nowhere.

## 3. Use what you changed

- **A post**: write one on Posts, publish it, and read it on the site at `/blog/<slug>`; take it back to a draft and see it gone from the list,
  the search and `/feed`.
- **A schedule**: set a post for two minutes from now and see it come out by itself.
- **A comment**: write one signed in on the site, approve it on Comments, and see it under the post.
- **A lock**: give a post, or its category, a permission, and read the list as a guest and as somebody who holds it.
- **A language**: open the post in a second language of the site, right to left too.
- **A component**: open its page on the site and in the page builder, where it draws without a visitor.
- **Analytics**: read a post, wait a minute for its view to be written, and find it there.
- Do it wrong: an empty form, a bad value, the same link twice, a link changed by hand.
- Do it as a master on All sites and as a site admin, on a phone's width, on a second site.

## 4. One thing that must be refused

| Try | The answer |
|---|---|
| open `/admin/dashboard/blog` as somebody with no permission | the page does not open |
| open `/admin/dashboard/blog/posts` as somebody who holds only `admin:dashboard:blog:comment` | the page does not open |
| ask for a draft or a locked post by its address, as a guest | the page says there is no such post, or asks to sign in; the title is nowhere |
| publish as a blogger whose profile may not publish directly | the form says so and the post stays a draft |

## 5. Show it

What you did and saw (a picture with its address), what was refused and with what sentence, the errors of the browser
console and server log or that there were none, and what you did not try. A wrong page is a finding even if your change
did not cause it: name it, fix it only when it is part of the task.

# Glossary

One word for one thing. The words of a tenant are the host's.

| Word | Meaning |
|---|---|
| Site | a tenant of the CMS; its rows carry `site_id` |
| Master user | a user with no `site_id`: reaches every site, limited by permissions |
| Site user | a user of one site: reads and writes only that site |
| Global record | a row with no `site_id`, seen by every site and written only by a master; the blog has none |
| Post | an article, `MishkaBlog.BlogPost`. It is a draft, scheduled, published or archived |
| Collection | a group posts are filed under, `MishkaBlog.Collection`. The site, its pages and `blog:category` call it a **category** |
| Blogger | who writes posts on one site, `MishkaBlog.Blogger`, one profile a user and site. A page calls them **author** |
| Team | several bloggers with permissions of their own, `MishkaBlog.Team` |
| Edition | one language of a post, a collection or a tag; the editions of one share `language_group_id` |
| Lock | the permissions a post, a category or a tag asks of its reader; an empty one opens for everybody |
| View | one reading of a post, counted by day in `MishkaBlog.PostViewDaily` |
| Term | a category, a tag or a blogger, as what a feed is narrowed to |

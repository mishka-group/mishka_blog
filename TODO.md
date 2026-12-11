# TODO

- [ ] The lock keeps `localize` at 1.11.x: the released mishka_cms_core writes dates in English with localize 1.12+. Do not run `mix deps.update localize` (or `--all` without checking the dates tests) until a mishka_cms_core release reads `matched_locale_id`; then raise blog's `mishka_cms_core` requirement to that release and update the lock from Hex. Tracked in [mishka-group/mishka_cms_core#183](https://github.com/mishka-group/mishka_cms_core/pull/183).

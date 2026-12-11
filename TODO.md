# TODO

- [ ] Lift the `{:localize, "~> 1.11.0"}` hold in `mix.exs` once a mishka_cms_core release reads `matched_locale_id` (localize 1.12+) and requires the localize it needs: raise blog's `mishka_cms_core` requirement to that release, drop the `localize` line, and resolve the lock from Hex. Tracked in [mishka-group/mishka_cms_core#183](https://github.com/mishka-group/mishka_cms_core/pull/183).

# A comment's parent is on the same post

- **Done**: branch `fix/comment-parent`. `resources/__validations/parent_in_thread.ex` holds the rule for every action of a comment, and
  `resources/__helpers/comment_thread.ex` gives the form's Parent Comment the same choices.
- **The rule**: the parent is of the same post and not below the comment; a comment with replies stays on its post. It is asked on
  a create with a parent (one read) and on an update that changes the parent or the post, so other updates cost nothing.
- **Rows from before**: a reply whose parent is on another post is shown on that other post's page, under the parent, and is missing on its
  own. The page does not break. Nothing was migrated: open the comment in the admin and pick a parent of its post.
- **Checks**: the tests of the change and of every comment, link and boundary rule. `mix ci` was not run on the owner's Mac; the pull
  request's CI is the gate.
- **Files for agents**: index and changelog. Not needed: skill, usage rules (no new event or setting), glossary, ADR, friction, todo.
- **Guessed**: nothing.
- **Next**: none.
- **Questions for the owner**: none.

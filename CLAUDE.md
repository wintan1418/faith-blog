# Project notes for Claude

## Git commits

- **Never add `Co-Authored-By: Claude` (or any co-author trailer naming the user) to commit messages.** Just write the commit message and end it there. No trailers, no attribution lines.

## Code structure rules

- **One job per class.** If a file needs a long `case` on a type to decide what to do, that type wants its own class.
- **Reuse before copying.** Look for an existing helper, partial, concern or service before writing a second one.
- **Screens are server-rendered partials,** not HTML strings built in JavaScript.
- **No new `!important` and no inline `style=`.** Put styles in the component's stylesheet. Existing rules stay as they are.
- **New notification types go in a kind class** under `app/models/notification/kinds/` (the family it belongs to, or a new file; see `Notification::Kind`), never in `notification.rb`. Add a case for it to `test/models/notification_kinds_test.rb` and re-record.
- `bin/css_guard` (CI lint) fails if `!important` in stylesheets or `style=`/`style:` in views goes above `config/css_guard.yml`; after removing some, run `bin/css_guard --update` to lower the baseline.

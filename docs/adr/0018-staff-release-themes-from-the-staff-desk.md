# Staff release Themes from the Staff desk

ADR 0017 kept each Theme's released marker in the API's list of Themes, in code, so releasing a Theme took a one-line API pull request and a deploy. Admins and Superadmins now release and unrelease Themes on the Staff desk instead. The list of Themes, meaning each key and name, stays in code, because a Theme also needs a stylesheet that ships with the website. Only whether a Theme is released moves to the database, as one row per released Theme recording who released it and when. Only the latest release is kept.

We rejected two alternatives. One Feature per Theme was already rejected in ADR 0017, and nothing has changed since: it would still grow the Feature list with every Theme, and Members still can't hide a Theme. Keeping the marker in code meant staff needed a developer and a deploy to launch a Theme, or to pull one that misbehaves.

## Consequences

- Supersedes ADR 0017's "releasing it is a one-line API change". Adding a Theme still needs an API release that adds its key, plus the website release that ships its stylesheet. A newly added Theme starts unreleased.
- The club's default Theme is always released and can't be unreleased.
- A release row whose Theme is no longer in code is ignored. Members who chose that Theme see the default, which is ADR 0017's rule for a key the API no longer knows.
- Unreleasing keeps every Member's stored choice, so it returns when the Theme is released again.
- A Theme release is not a Pending Change. Pending Changes come from merged pull requests (ADR 0016), so staff write a Theme's Patch line by hand.
- The bot never draws Themes, so a release queues no bot job.

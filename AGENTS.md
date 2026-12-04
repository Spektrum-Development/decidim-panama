# Contributing to Decidim Panamá

## Code and specs

- Follow the repository's Rails and Decidim conventions. Use the versions pinned in `.ruby-version`, `.node-version`, and the lockfiles.
- Make changes in the application or the relevant local engine. Keep Content Review code and its specs under `decidim-content_review/`. Preserve unrelated working-tree changes and avoid editing installed gems.
- Add RSpec coverage for every feature and a regression spec for every bug fix. Exercise the normal entry point with a request or system spec when behavior crosses routes, views, or permissions. Cover organization isolation when a feature reads or changes tenant data.
- Add user-facing strings to the relevant English and Spanish locale files. For Content Review schema changes, add the engine migration, install it into the application, and update the schema from the migration.

## Upstream overrides

- Every override of upstream code needs an entry in the appropriate `spec/lib/overrides_spec.rb`. Use the root spec for application overrides and `decidim-content_review/spec/lib/overrides_spec.rb` for Content Review overrides. This includes Deface overrides, replacement templates, and Ruby patches.
- Record the upstream gem, the upstream file path, and the MD5 of the original file from the version pinned in `Gemfile.lock`. If multiple overrides target the same upstream file, use one entry in that spec. If a checksum changes after a dependency update, review the upstream change and verify the override before refreshing the checksum.
- Run the corresponding override spec and a behavior spec through the actual render or execution path. A matching checksum alone does not verify that the override takes effect.

## Checks before handoff

- Run every spec command with `DEBUG` unset. Use `env -u DEBUG` and check that local environment setup does not reintroduce it. An empty value, `0`, and `false` still define the variable.

  ```sh
  env -u DEBUG bundle exec rspec spec/
  env -u DEBUG bundle exec rspec decidim-content_review/spec/
  ```

- Start with focused specs, then run the affected suites. Use the test database and the setup in `.github/workflows/test.yml` when PostgreSQL, Redis, or compiled assets are needed.
- Every change must pass the applicable linters. Run `bundle exec rubocop -P` as CI does. Run `bundle exec erb_lint` with the changed template paths, including changed Deface ERB templates. Apply the repository's ESLint, Stylelint, or Prettier configuration when changing the corresponding assets.
- Fix offenses introduced by the change. Before handoff, run `git diff --check` and report which checks ran, any failures, and any checks blocked by the local environment.

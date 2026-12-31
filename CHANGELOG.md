# Changelog

## [Unreleased]

## [1.5.1] - 2026-12-31

- Fixed: the walkthrough dialog was light or dark as the visitor's system is,
  even on a page with its own theme switch, so an app set to dark could show a
  white dialog. It now follows the page's CSS `color-scheme`, which daisyUI
  declares with each theme. A page that declares nothing, or `light dark`,
  still follows the system. A switch that changes an attribute or class on
  `<html>` applies at once, also to an open dialog.
- Costs: a page that declares only `color-scheme: light` now gets a light
  widget for visitors whose system is dark, where it was dark before. A theme
  switch that only toggles a class has to declare `color-scheme` too. The
  dashboard still follows the system.

## [1.5.0] - 2026-12-17

- The dashboard's list and a tutorial's page are drawn in the browser by
  `dashboard.js` from JSON, the way livechat's inbox is. They look the same, at
  the same URLs (`/tours`, `?tour_id=`, `/tours/:id`), and the new and edit
  forms are still rendered by the server. What differs:
  - Opening a tutorial, switching tabs, searching and clearing happen in place,
    and Back and Forward walk through them.
  - The list picks up new and changed tutorials by itself, every 15 seconds
    while the tab is in front. It never redraws the open tutorial, so a video
    that is playing keeps playing.
  - Publish, Move to drafts, Delete and Refresh video data update the page and
    say nothing in a banner; a refusal (a default-language tutorial with
    translations, a language that is not available, video data that could not
    be fetched) is shown next to the buttons. Refresh video data used to end on
    the edit form and now stays where it is.
  - When the session or its CSRF token has expired, the page reloads once
    instead of failing.
  - A tutorial's description is still Action Text's sanitised HTML. It is the
    only thing the script sets as HTML, and it removes scripts and event
    handlers from it again before it is shown.
- Fixed: searching for a key that contains `_` or `%` found nothing on SQLite,
  which has no default LIKE escape character, so `billing_setup` could not be
  found by typing it, or by picking it from the suggestions.
- Costs: the list and a tutorial's page now need JavaScript. The endpoints they
  used are gone, all private: `PATCH /tours/:id/publish` and `/unpublish`,
  `DELETE /tours/:id`, and `POST /tours/:id/refresh_video_metadata` and
  `/add_translation`, with their `*_tour_path` helpers. From Ruby, use
  `tour.update!(status:)` and `#destroy!`. The JSON under `<mount>/dashboard/`
  is private too and may change in any release. A host with Action Text under
  `ractorize!` serves it from the main Ractor, as it already did the HTML. No
  migration and no initializer change.

## [1.4.0] - 2026-12-12

- Added `ProductTours.available?(key, request)`: true when a trigger for that
  key would open a tutorial for this request. Use it to show a fallback, such
  as a help link, instead of a trigger that raises in development. Hosts no
  longer need to copy the locale fallback to find out.
- Added `ProductTours::Tour.resolve(key, locale:, scope: Tour.all)`, the record
  a trigger opens: the locale's own, else the default locale's only when the
  locale has none. Pass `scope:` to narrow it, such as `Tour.published`. The widget's
  endpoints now use it too, so the two cannot drift apart.
- The gem now describes itself as in-app video tutorials for Rails, which is
  what it does, instead of product tours, which most people read as tooltips
  pinned to page elements.
- Costs: none. Both methods are new public API under the 1.x contract.

## [1.3.4] - 2026-12-11

- Fixed: on Rails main, `ractorize!` failed at boot for an app with an
  `enum` on any model, raising `Ractor::IsolationError` ("cannot make a
  shareable Proc because the outer variable 'validate' may be reassigned").
  Rails main now wraps each attribute decorator in another object, and the
  Ractor bridge only recognised a bare Proc; it now follows the wrapper down
  to it. Released Rails versions were never affected.
- Costs: none. Apps that never call `ractorize!` run no new code.

## [1.3.3] - 2026-12-11

- A tour's own page has an `h1`: its title, which beside the list stays an
  `h2` under the dashboard's heading. Screen reader users who jump to the
  page's main heading land on the tour. It looks the same as before.
- Costs: none for hosts. A host stylesheet that targets the title as
  `.preview-card > h2` matches only the list view now.

## [1.3.2] - 2026-12-11

- Dashboard text and badge colours reach 4.5:1 contrast in light and dark
  mode. Light mode: muted text is darker (`#5f6673`), and so are the
  success (`#15803d`) and warning (`#b45309`) fills behind white badge text.
  Dark mode: the accent and status colours are lighter (`#60a5fa`, `#4ade80`,
  `#fbbf24`, `#f87171`, `#9aa2ab`) and the text on them is dark, because the
  same colours are also links and labels on the dark surface, and no single
  shade passes in both places. Links inside running text are underlined.
- The player underlines links in tour descriptions, and in dark mode its
  links and errors use light colours that are readable on its dark surface. The status tabs are no longer a second
  unnamed `nav` landmark. The dashboard layout sets `lang`.
- Costs: the dark dashboard looks different. Primary buttons, the active
  tab and badges are light with dark text where they were saturated with
  white text. Badge text now comes from a new `--pt-on-fill` property
  (white in light mode, `#111418` in dark); a host that restyles badges
  through the `--pt-*` properties should set it too.

## [1.3.1] - 2026-12-03

- Add Slovenian labels for tour navigation, the player, and its captions menu.
  Hosts still provide their own tutorial content.

## [1.3.0] - 2026-11-09

- **A direct video can be a path on the host app**, such as
  `/tutorials/billing.en.mp4`, like the poster and captions already could. The
  tour then plays from whichever environment holds the record, rather than
  pointing a copied staging or development database at production media.
  Protocol-relative (`//host/…`) and bare relative paths are still rejected.
- The dashboard's video field is now a text field, since the browser's URL
  field refuses a path. It costs the browser's own URL check; the model's
  validation still decides.

## [1.2.0] - 2026-11-03

- **Direct and uploaded videos can carry a poster and captions.** A tutorial
  takes a `poster_url` and a WebVTT `captions_url` in its own language; the
  widget sets the poster and adds a captions track labeled with the language's
  own name, from a new `captions_label` key in all 26 locales. Without a
  poster, the player still seeks to an early frame. Provider embeds are
  unchanged, and a poster or captions on one is a validation error rather than
  a silently ignored field. The modal's video also gains an accessible name.
- Both fields accept a relative path or an HTTPS URL, nothing else. A `.vtt`
  on another origin needs CORS, and the gem does not touch `media-src` or
  `img-src`: the host's policy decides what loads.
- A new translation copies the poster and drops the captions, since the
  source's captions are in the wrong language.
- **Costs an upgrade step for existing installs.** Fresh installs get both
  columns. Installs from 1.0 or 1.1 run `bin/rails generate
  product_tours:upgrade` and migrate; until they do, the model reports
  `captions_supported?`/`poster_supported?` as false, the dashboard hides both
  fields and everything else works as before. The upgrade migration checks
  each column first and is reversible.

## [1.1.0] - 2026-10-18

- Add Rails edge CI and experimental Ruby 4.0+ Ractor request support. The host
  must opt into `Rails.application.ractorize!` and use the upstream Rack/I18n
  dependencies documented in `docs/ractors.md`.
- Exercise actual multipart uploads and private downloads in worker Ractors
  when Active Storage is installed, alongside the optional-dependency-free host.
- With Action Text, dashboard/editor and tour-content responses run on the
  main Ractor because Nokogiri is not Ractor safe. Those paths buffer request
  bodies and responses and do not gain parallel execution; other paths stay
  on workers.
- Prepare immutable widget assets and a frozen configuration snapshot at
  Ractorization. Callbacks still run for each request, with isolated captures;
  callbacks that capture mutable state fail at boot with the setting name.
  Normal Rails boots retain mutable configuration and lazy asset loading.
- Bridge framework operations that are not yet Ractor safe (mounted URL
  generation, digests/key derivation and attribute factories) to the main
  Ractor. This adds dispatch overhead in Ractor mode; it is compatibility
  support, not a claim of improved throughput. Existing Rails 7.1–8.1 installs
  need no migration or initializer changes.

## [1.0.0] - 2026-08-11

- **The record is a tour, all the way down.** `ProductTours::Post` is now
  `ProductTours::Tour`; fresh installs create `product_tours_tours`, linked
  steps use `action_tour_key`, lifecycle payloads use `tour_id`, the widget
  resolves `/widget/tour`, and dashboard resources live under `/tours`. There
  is deliberately no `Post` compatibility alias: v1 is the point where the
  public vocabulary becomes honest and then freezes under semantic versioning.
- Existing 0.3.x installs must rename the `product_tours_posts` table to
  `product_tours_tours` and its `action_post_key` column to `action_tour_key`
  before booting 1.0.0. Host code must replace `ProductTours::Post`, old
  dashboard paths, and the old `post_id` lifecycle payload key. Fresh installs
  need no upgrade migration.
- Added one headless-Chrome system test that opens a linked walkthrough, moves
  Next and Back, and finishes it. Capybara and Selenium are development/test
  dependencies only; the runtime gem API and dependency surface are unchanged.
- Refreshed the PRD's shipped version, database-index contract, acceptance
  wording, compatibility wording, and the missing release comparison links.
- **Uploaded videos now stay behind the engine gate.** The media controller
  streams full and byte-range responses directly after authorization instead of
  redirecting to a reusable signed Active Storage blob URL. Hosts gain the
  privacy promised by the existing docs without losing playback or seeking.
- **Hosts that load Action View from an initializer boot normally.**
  `WidgetHelper` is required from `lib` before the engine registers its Action
  View hook; a dummy-host initializer reproduces that early load on every test
  boot. `product_tours_tag` is unchanged.
- The documented model, configuration, route/helper, key, event, and callback
  surface is now the stable 1.x API. Added a security policy with explicit
  content, event, deletion, and retention boundaries.
- Supported combinations are Ruby 3.2 through 4.0 and Rails 7.1 through 8.1.
  Rails now has a `< 9` upper bound. Release validation builds the gem, verifies
  RubyGems indexing, and creates the GitHub Release. Generator tests write only
  under ignored root `tmp/`, so tests cannot contaminate later lint runs.

## [0.3.3] - 2026-08-08

- **The demo walkthrough is now a tour of Product Tours itself.** Its linked
  steps explain host-owned triggers, post chaining, optional video, drafts,
  locale-stable keys, lifecycle events, direct and uploaded video delivery, and
  completion. The standalone buttons still exercise every provider, a draft,
  a missing key, and an action URL, while making the purpose of each case clear.
- English, French, and Bulgarian demo posts carry the educational copy. Rich
  descriptions are added when Action Text is installed; title-only installs
  still get the guided sequence. The provider videos remain generic examples.
- `product_tours:seed_demo` preserves demo keys and refreshes their content, so
  rerunning it overwrites edits to those gem-owned posts. Tutorials with other
  keys are not touched.

## [0.3.2] - 2026-08-08

- **Video tutorials are comfortably watchable without entering full screen.**
  Text-only dialogs remain compact at 440px, while a tutorial containing video
  automatically expands to 760px on desktop. Once a video appears in an open
  walkthrough, the dialog stays wide for its remaining steps so the layout does
  not jump back and forth. Mobile dialogs remain full-screen. There is no new
  configuration or API to adopt.

## [0.3.1] - 2026-08-08

- **Hosts can handle lifecycle events with their own request context.** Set
  `config.on_event` to a callable accepting `(name, payload, request)` when a
  `viewed`, `dismissed`, or `completed` signal must resolve a signed session,
  user, account, or tenant that deliberately does not belong in the gem. The
  existing `ActiveSupport::Notifications` events and their minimal payloads are
  unchanged. The hook runs inline, so slow work should be enqueued; exceptions
  are logged and never turn a working tutorial action into a visitor-facing
  failure.

## [0.3.0] - 2026-08-05

- **One design system across the family.** The stylesheet now opens with a
  shared core — the colour tokens, `.page-head`, `.tabs`, `.filters`, `.card`,
  `.badge`, buttons and form controls, and the `.dashboard-shell` +
  `.record-row` + `.detail-panel` two-pane dashboard — identical in all five
  gems of the family, apart from the `--pt-` prefix. The five had drifted:
  sidebars between 380px and 430px, reading columns between 860px and 1020px,
  two different tab styles and three different button styles. The sidebar is
  now 330–430px everywhere, a reading page 1020px, a dashboard 1280px.
  Everything below the `GEM-SPECIFIC` banner is what only this gem has.
- **The dashboard markup uses the shared class names.** `.post-panel` is
  `.detail-panel`; everything else already used the shared vocabulary, which
  this gem's dashboard had the most of. If you styled or scripted
  `.post-panel` in a host app, that is the breaking change — no configuration,
  route or database change is involved.
- **The narrow-screen rules work again.** The `max-width: 760px` block sat above
  the component rules it means to override, and CSS nesting adds no specificity,
  so the desktop grid won every tie: showing one pane at a time on a phone had
  quietly stopped working. The media query moved to the end of the file.
- Smaller fixes that came with the shared core: a submit input is styled as a
  button rather than a full-width field, the filter row keeps its search box and
  button on one line, and a `code.key` truncates inside a list row instead of
  wrapping over three lines.

## [0.2.2] - 2026-08-04

- Restored the intended dashboard width after CSS scoping and documented the
  shared five-gem family conventions.

## [0.2.1] - 2026-08-04

- Restored the dashboard layout rules that the new scoped wrapper had
  accidentally overridden.

## [0.2.0] - 2026-08-04

- **`config.admin_layout` now works on its own.** The dashboard's stylesheet and
  script were declared in the gem's layout, so replacing that layout dropped
  both and the dashboard rendered unstyled with its client-side behaviour dead.
  They move into the views, so every layout gets them with nothing asked of the
  host.
- **The dashboard stylesheet no longer claims selectors it does not own.** It
  styled bare `*`, `html`, `body` and `a`, and its `.container`, `.card` and
  `.tabs` are names other frameworks use too, so a host that did load it had its
  own chrome restyled. Component rules now nest inside a `.pt-dashboard` wrapper
  the views render, and every custom property is `--pt-` prefixed so it can
  neither overwrite a host's nor be overwritten. The page-frame rules stay keyed
  to the body classes only the gem's own layout sets.
- **Added `config.base_controller_class`.** Name the controller your own admin
  inherits from and the dashboard adopts its layout, helpers, authentication and
  request context — the things `admin_layout` cannot give you. It reparents the
  dashboard only; the widget, tour-resolution and media endpoints stay on the
  engine's public controller, so it can never demand a staff session from a
  visitor. Default is unchanged.
- **Migrations follow the host's `primary_key_type`,** the same
  `Rails.configuration.generators` lookup Rails' own Active Storage, Action Text
  and Action Mailbox migrations do. A uuid-keyed app has a uuid
  `active_storage_attachments.record_id`, so a bigint table here could never
  hold a video: `attach` raised `NotNullViolation`. A host that set nothing gets
  an identical migration to before.
- **Dropped the `id: /\d+/` constraint on the media route,** which was what
  forced the table to be bigint. It was never load-bearing: every fixed-name
  route is declared first.
- **Dropped the redundant `(locale)` index.** A B-tree serves any leftmost
  prefix, so `(locale, key)` already covered it; it only cost write time and
  disk. Existing installs keep theirs until they drop it:
  `remove_index :product_tours_posts, :locale`.
- A `BackboneTest` now fails the build on any of the above regressing.

## [0.1.2] - 2026-08-04

- Added `AGENTS.md`: install and integration instructions written for coding
  agents — that tutorials are content managed in the dashboard rather than
  created from migrations, the key format, the request-shaped config lambdas,
  that the engine appends provider hosts to the app's `frame-src`, and the
  `product_tours.unresolved_trigger` notification that turns "my button does
  nothing" into a log line. It ships inside the gem, so
  `cat "$(bundle show product_tours)/AGENTS.md"` works from a host app.
- The dummy app pins `queue_adapter = :test` for the test suite. Attaching a
  video enqueues Active Storage's analysis job, and the default `:async` adapter
  runs it on a background thread with its own database connection — writes no
  test transaction covers, which is how a suite starts failing order-dependently
  in a test that never created a row. No effect on the gem itself.

## [0.1.1] - 2026-08-04

- Reworked the README into an installation-first, skimmable product guide that
  accurately documents walkthroughs, video providers, translations, demo data,
  configuration, lifecycle events, security, and intentional non-goals.
- Replaced the implementation-era PRD with a concise contract for the shipped
  product boundary and current behavior.
- Added real desktop dashboard, editor, walkthrough, and mobile screenshots from
  the seeded dummy application.

## [0.1.0] - 2026-08-03

- Initial Rails engine, post dashboard, modal widget, video providers,
  lifecycle notifications, installer, and demo seed task.
- Linked Post actions with same-modal navigation, an in-memory Back stack, and
  self-explanatory action choices in the dashboard.
- Development installs now seed provider and multi-step demos automatically;
  the installer and seed task print a copy-ready ERB trigger block.
- Clarified the permanent host/gem boundary: host apps own trigger timing,
  Help menus, analytics persistence, reporting, and vendor integrations.
- Added immediate oEmbed-backed form previews, first-frame direct-video
  previews, automatic CSP `frame-src` merging, language controls, key
  normalization, and a simpler form layout.
- Aligned the public modal shell and mobile behavior with the shared visual
  patterns used by the `testimonials` and `ideasbugs` gems.
- Added explicit Publish and Move to drafts dashboard actions, and linked the
  seeded walkthrough through every supported video provider.
- Aligned the admin dashboard with the shared sibling-gem page, card, queue,
  detail, action, and responsive patterns; post metadata now lives in Details.
- Added copy-ready launchers for a seeded draft post and an intentionally
  missing key so developers can exercise both unresolved-trigger paths.
- Reduced configuration to host gating, layout, mount path, and optional storage;
  locale resolution now follows current then default locale, production failures
  report through `Rails.error`, and lifecycle payloads contain no gem-owned user,
  tenant, or visitor identity.
- Renamed admin-facing records to tutorials, put Published before Draft, made
  identity fields full-width, and replaced simultaneous URL/upload inputs with a
  clear video-source choice.
- Simplified lifecycle notifications to tutorial, page, and source context;
  removed navigation/progress metadata and inconsistent video-ended completion.
- Made the default locale the canonical admin tutorial list; new product tours now
  start in that locale and translations are added and opened from each tutorial.
- Removed generic tutorial duplication now that translations provide the only
  intentional content-copying workflow.

[Unreleased]: https://github.com/yshmarov/product_tours/compare/v1.3.1...HEAD
[1.3.1]: https://github.com/yshmarov/product_tours/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/yshmarov/product_tours/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/yshmarov/product_tours/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/yshmarov/product_tours/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/yshmarov/product_tours/compare/v0.3.3...v1.0.0
[0.3.3]: https://github.com/yshmarov/product_tours/compare/v0.3.2...v0.3.3
[0.3.2]: https://github.com/yshmarov/product_tours/compare/v0.3.1...v0.3.2
[0.3.1]: https://github.com/yshmarov/product_tours/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/yshmarov/product_tours/compare/v0.2.2...v0.3.0
[0.2.2]: https://github.com/yshmarov/product_tours/compare/v0.2.1...v0.2.2
[0.2.1]: https://github.com/yshmarov/product_tours/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/yshmarov/product_tours/compare/v0.1.2...v0.2.0
[0.1.2]: https://github.com/yshmarov/product_tours/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/yshmarov/product_tours/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/yshmarov/product_tours/releases/tag/v0.1.0

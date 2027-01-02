# AGENTS.md — oblyk-api

Guide for AI coding agents working in this repository. Read it before changing anything.

Oblyk is an open-source climbing community platform (crags, routes, gyms, logbooks, contests, spray walls…).
This repo is the **JSON API** (Rails, API-only). The front end lives in a separate repo: [oblyk-app](https://github.com/oblyk/oblyk-app).

---

## 1. Ground rules (read first)

- **Never commit, push, merge, rebase, tag or delete branches.** The maintainer commits themselves. Leave changes in the working tree.
- **Someone may be editing the same files at the same time.** Run `git status` / `git diff` before editing a file and never overwrite or revert changes you did not make. Do not use `git restore`, `git checkout -- …`, `git reset --hard`, `git stash drop` or `git clean`.
- **Do not edit `db/schema.rb`, `db/migrate/**`, `Gemfile.lock`.** If a schema change is needed, describe the migration (or write it in your answer) and let the maintainer create it.
- **No destructive DB commands**: no `db:drop`, `db:reset`, `db:setup`, `db:schema:load`, `db:rollback`, `db:migrate:down|redo`, `db:purge`, `db:truncate_all`, `db:seed`, and no direct `mysql` client.
- **No `rubocop -a` / `-A` / `--autocorrect`.** Run RuboCop to *report*, then fix offences by hand in the files you touched.
- **Never read or print secrets**: `config/master.key`, `config/local_env.yml`, `.env*`, `keys/`, `config/gsc.keyfile.json`.
- **No deployment**: no `cap`, `ssh`, `scp`, `rsync`.
- Do not `docker compose down -v` or prune volumes (local data lives there).

These rules are enforced in `.claude/settings.json`; follow them whatever tool you are.

---

## 2. Stack

| Item | Value |
|---|---|
| Ruby | 3.4.13 (rbenv, see `.ruby-version`) |
| Rails | 8.1 (`ActionController::API`) |
| DB | MySQL 8 (docker, host port `13306`) |
| Cache / jobs | Redis (docker, port `16379`) + Sidekiq; memcached via Dalli |
| Search | Meilisearch (docker, port `17700`) via `meilisearch-rails` |
| Realtime | Action Cable (`app/channels`) mounted on `/cable` |
| Auth | JWT (`app/models/jwt_token/token.rb`) + organization API key |
| Serialization | `jsonapi-serializer` (`app/serializers`) and legacy `summary_to_json` / `detail_to_json` on models |
| History | `paper_trail` |
| Files | Active Storage (R2/S3, GCS), `ruby-vips`, `image_processing`, ffmpeg |
| Other | Stripe, Brevo (mail), wicked_pdf / prawn (PDF), rqrcode, money-rails |
| Tests | Minitest + fixtures, SimpleCov, parallel workers |
| Quality | RuboCop (rails-omakase + performance/rails/minitest), Brakeman, bundler-audit |

---

## 3. Running things

Local env vars come from `config/local_env.yml` (copied from `config/local_env.example.yml`). Infra: `docker compose up -d`.

```bash
bin/rails s                 # API on localhost:3000
bundle exec sidekiq         # background jobs (monitor: /sidekiq)
bin/rails c                 # console
```

In a non-interactive shell where rbenv shims are not on `PATH`, prefix with `rbenv exec` (e.g. `rbenv exec bundle exec rails test`).

### Tests

Always run the **targeted** tests for what you changed, not the whole suite:

```bash
bin/rails test test/models/spray_wall_route_test.rb
bin/rails test test/controllers/api/v1/spray_wall_routes_controller_test.rb:42
PARALLEL_WORKERS=1 bin/rails test test/models/gym_test.rb   # easier debugging
```

- Tests run in parallel (5 workers by default, `PARALLEL_WORKERS` / `TEST_NUMBER_OF_PROCESSORS` override).
- Coverage report: `coverage/index.html`, `coverage/coverage.json`.

### Lint & security

```bash
bin/rubocop app/models/foo.rb app/controllers/api/v1/foos_controller.rb   # report only
bin/brakeman --quiet --no-pager
```

Full CI pipeline is described in `config/ci.rb` (`bin/ci`): rubocop, bundler-audit, brakeman, tests, seeds.

---

## 4. Code layout

```
app/
  controllers/
    api/v1/            # main public/user API (≈120 controllers) — inherit Api::V1::ApiController
      sessions/        # sign in / sign up / refresh token / password
      log_books/       # user logbook endpoints (outdoor/indoor)
      statistics/
    api/embedded/      # read-only endpoints for embeddable gym widgets
    services/stripes/  # Stripe webhook
    cdn_cgi/           # dev-only emulation of Cloudflare image transforms
    concerns/          # Gymable, GymRolesVerification, UploadVerification, ImageParamsConvert
  models/
    concerns/          # Slugable, SoftDeletable, Archivable, Geolocable, Elevable, Publishable, …
    contest_service/   # contest ranking/results logic (Ranker, Result, Statistics)
    log_book/          # logbook charts/figures (indoor/outdoor)
    statistics/        # crag/gym statistics
    jwt_token/         # JWT encode/decode
  serializers/         # JSONAPI serializers (BaseSerializer), embedded/ for widgets
  services/            # external APIs (OSM, Google Maps, Roboflow, Stripe, VeloGrimpe, MyCompet…)
  jobs/                # Sidekiq/ActiveJob jobs
  channels/            # Action Cable channels (conversations, notifications, contests, spray wall)
  mailers/ + views/    # mail templates, PDF/JSON views
config/routes.rb       # all routes, big nested `namespace :api / :v1` block
lib/tasks/             # maintenance rake tasks (counters, slugs, fakers, cache…)
test/                  # mirrors app/: models, controllers, serializers, services, jobs, mailers, channels
```

Main domains: **outdoor** (Crag, CragSector, CragRoute, Area, GuideBook*, Park, Approach…), **indoor / gyms** (Gym, GymSpace, GymSector, GymRoute, GymLevel, GymOpener, GymChain, GymAdministrator, GymRole…), **spray walls** (SprayWall, SprayWallHold, SprayWallRoute + variants, SprayWallPipeline with Roboflow AI), **contests** (Contest, ContestStage, ContestCategory, ContestParticipant…, Championship), **community** (User, Follow, Conversation, Publication, Comment, Like, Notification, Locality/partners), **ascents & logbook** (Ascent, AscentCragRoute, AscentGymRoute, AscentSprayWallRoute, TickList, ClimbingSession), **billing** (IndoorSubscription*, GymBillingAccount, StripeCheckoutSession).

---

## 5. Conventions

### General
- Every Ruby file starts with `# frozen_string_literal: true`.
- Double-quoted strings (rails-omakase). Line length, method/class length and complexity cops are disabled — don't refactor just to satisfy them.
- Keep the existing style of the file you're in; don't reformat unrelated code.

### Controllers (`Api::V1`)
- Inherit `Api::V1::ApiController`. Every request must carry the `HttpApiAccessToken` header (organization key), otherwise `401` (`code_error: "invalid_api_key"`). If `INTERNAL_ORGANIZATION_IDS` is set, the other organizations can only read `/api/v1/public`.
- Authentication filters available in `ApiController`:
  - `protected_by_session` — requires a valid JWT (`Authorization: Bearer …`), sets `@current_user`, `Current.user` and paper_trail whodunnit.
  - `protected_by_super_admin`
  - `login?` — optional auth for public endpoints (sets `@current_user` if a token is present).
  - `forbidden` — standard 403 body `{ error:, code_error: "not_allowed" }`.
- Gym back-office controllers `include Gymable` (session + `@gym` + gym team check); finer checks via `GymRolesVerification`. Paid features use `protected_by_subscribed_plan`.
- Typical shape: `before_action` chain (`protected_by_*`, `set_*`), strong params in a private `*_params` method, `render json: …, status: :ok`.
- Validation errors: `render json: { error: @record.errors }, status: :unprocessable_content` (match what the controller already uses).
- Rendering:
  - newer code uses `serializer(FooSerializer, records, include: […], params: { current_user: @current_user, … })` (adds `json_type: "jsonapi.org"`);
  - older code uses `record.summary_to_json` / `record.detail_to_json`. Stay consistent with the endpoint you edit; prefer serializers for new endpoints.
- Pagination: Kaminari (`.page(params[:page])`).
- Avoid N+1: use `includes`, and precompute per-collection data (see `SprayWallRoutesController#index` passing sets through serializer `params`).

### Models
- Validation error messages are i18n keys (e.g. `blank: "is_mandatory"` in `config/locales`), tests assert on those keys.
- Reuse concerns (`Slugable`, `SoftDeletable`, `Archivable`, `Geolocable`, `Publishable`…) rather than reimplementing.
- `Current.user` / `Current.user_id` give the requesting user inside models (e.g. `my_ascents` scopes).
- Counter caches and `refresh_count!`-style methods are common: keep counters in sync when adding associations.
- Searchable models (`Crag`, `CragRoute`, `Gym`, `Area`, `User`, `Town`, `Word`, `GuideBookPaper`) are indexed in Meilisearch.

### Serializers
- `summary_to_json` / `detail_to_json` are being replaced by serializers: don't add new ones. One serializer per model, no `FooDetailSerializer`.
- Detail-only attributes are optional, enabled by `params` and absent by default: `with_versions_count: true` for an isolated or costly attribute (see `WordSerializer`), `with_details: [ :Crag ]` for a group of attributes. Name the type because `params` also apply to included records.
- Only exception: private data of the signed-in user (`email`, `ws_token`…) goes in a separate `CurrentUserSerializer`, never in `UserSerializer`.
- When migrating a model, compare both outputs with `assert_serializer_parity` (`test/support/serializer_parity_helper.rb`). Legacy `creator` becomes `user`, `openers` becomes `gym_openers`. No cache in serializers: use `includes`.
- Inherit `BaseSerializer` (JSONAPI). Use `lazy_load_data: true` on heavy relations, `params[:current_user]` for per-user flags, `include_attachments` for Active Storage URLs.

### Jobs / mailers / channels
- Jobs in `app/jobs` (Sidekiq adapter, queues in `config/sidekiq.yml`). Mails go through Brevo in prod, `letter_opener` in dev.

---

## 6. Writing tests

- Every change to a model, controller, serializer, service or job should come with tests in the mirrored path under `test/`.
- Use fixtures (`test/fixtures/*.yml`, all loaded). Add fixtures rather than building large objects inline; keep fixture names explicit.
- External HTTP services must be stubbed (`minitest-mock`), never called for real.
- Meilisearch is disabled by default in tests (indexing waits for the server and is slow). Wrap real searches, including their `index!`, in `with_meilisearch { … }` (`test/support/meilisearch_helper.rb`); a search outside of it raises an error.
- Controller tests: `ActionDispatch::IntegrationTest` inside `module Api; module V1`, using `AuthHelper` from `test/support/auth_helpers.rb`:

```ruby
# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class CragsControllerTest < ActionDispatch::IntegrationTest
      setup do
        @crag = crags(:rocher_des_aures)
        @headers = api_headers(user: :normal_user)          # JWT + org key
        @public_headers = api_access_token_headers           # org key only
      end

      test "should get show" do
        get api_v1_crag_url(@crag), headers: @headers
        assert_response :success
        assert_equal @crag.id, response.parsed_body["id"]
      end
    end
  end
end
```

- Model tests: `ActiveSupport::TestCase`; cover validations, callbacks, scopes and public methods.
- Coverage target: new code fully covered (≥ 98 %), modified files ≥ 90 %.
- Cover the authorization paths (anonymous → 401/403, non-owner / non-gym-team → 403, owner → 2xx).

---

## 7. Before you hand over

1. Targeted tests pass (`bin/rails test <files>`).
2. `bin/rubocop <changed files>` is clean (fixed manually).
3. `bin/brakeman --quiet --no-pager` shows no new warning if you touched controllers/queries.
4. If a migration is needed, it is described, not created.
5. Summarise what changed and what remains; do **not** commit.

---

## 8. Useful console snippets

```ruby
# Organization API key
org = Organization.create!(name: "Dev", email: "dev@example.com", api_usage_type: "personal")
org.api_access_token

# User JWT
user = User.first
exp = Time.now.to_i + Rails.application.config.jwt_session_lifetime
JwtToken::Token.generate(user.as_json(only: %i[id first_name last_name]), exp)

# Rebuild Meilisearch indexes
[GuideBookPaper, Area, Gym, Word, User].each(&:ms_reindex!)
Crag.includes(:areas).ms_reindex!
CragRoute.joins(:crag, :crag_sector).includes(:crag, :crag_sector).ms_reindex!
Town.includes(:department).ms_reindex!
```

Sample HTTP requests live in `http_client/`.

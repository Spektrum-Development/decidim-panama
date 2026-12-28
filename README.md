# decidim_panama

Free Open-Source participatory democracy, citizen participation and open government for cities and organizations

This is the open-source repository for decidim_panama, based on [Decidim](https://github.com/decidim/decidim).

## Content review engine

The local gem in [decidim-content_review](decidim-content_review) loads with
the application and uses the project's locked Decidim Proposals and Meetings versions.
The admin engine is mounted under `/:locale/admin/content_review`.

The Proposals component setting **Hold participant proposals for review until
a state is assigned** keeps participant submissions private until staff publish
a proposal answer with a state. Participants can start another proposal while a
submission is under review. When **Publish answers immediately** is enabled,
saving the answer also publishes the proposal. Enable proposal answering in the
component and its active step when using the hold.

Set `CONTENT_REVIEW_REQUIRED_ANSWER_LOCALES=en,es` to require English and
Spanish before publishing a proposal answer. Other enabled languages may be
left blank. Use comma-separated locale codes. Each organization only checks
languages it enables. Leave the setting unset or blank to use Decidim's
default publication behavior without extra translation checks. If a nonempty
list matches none of the organization's languages, all enabled languages are
required. Drafts can still be saved with incomplete translations.

In **Content Review → Proposals**, organization administrators can filter
by kind, read each submission inline and publish selected opinions and
personal experiences with the component's **Reviewed** answer. **Send to
fact-checking** adds the **Factual claim** kind, keeps the original tags
and leaves the submission private. The component's **Preview** action opens
the admin detail page for held proposals.

The dashboard matches existing taxonomies by exact English name within each
organization. You can create these in Decidim or use Spektrum's setup script.
The following optional environment variables show the defaults. Blank values
also use the defaults.

```sh
CONTENT_REVIEW_KIND_TAXONOMY="Kind of submission"
CONTENT_REVIEW_FACT_CHECK_TAXONOMY="Factual claim"
CONTENT_REVIEW_QUICK_TAXONOMIES="Opinion,Personal experience"
```

The first name identifies the root. The other names identify direct children.
Separate quick review names with commas. A fact-check tag always excludes a
submission from quick publication, even if listed in both settings. Changing
these settings does not create or rename records.

Quick publication requires the component's **Reviewed** proposal answer template linked to
its `reviewed` state, with answering enabled in the component and active
step. Review submissions with attachments, other kinds or existing answers
individually. If any selection becomes ineligible, the whole batch stays
unchanged.

The Meetings component has a **Require approval for meeting registrations**
setting, off by default, for official meetings. Apply the migrations before using it. Existing
registrations and new requests start with approval status `interest`. The
migration preserves Decidim's registration status and form responses and sends
no notifications. Only confirmed registrations in an approval-enabled component
occupy slots or qualify for check-in or public attendee displays.

Confirming a new request awards its meeting badge point. Cancelling removes
the recorded point. Older approval records keep their historical score because
the original registrations did not record individual awards.

Participants can register or withdraw their interest from the meeting page.
The registration form keeps the meeting's questions and terms, and the meeting
page shows the current approval status. Each status sends its own email and
in-app notification. Confirmation includes a plain-text registration code and
an email calendar attachment.

Staff can customize the English and Spanish page and email copy in Term
Customizer under `decidim.content_review.meeting_registration`. Notification
copy is under `decidim.events.content_review.meeting_registration`.

Staff can open **Review registrations** from a meeting's registration settings
to filter by status, see totals, and confirm or decline requests. The CSV export
includes registration form responses. Attendance is managed separately.
The **Meetings** tab in global Content Review lists meetings with on-platform
registrations and links directly to the registration page for each meeting.

Add engine migrations under `decidim-content_review/db/migrate`. To install
a new engine migration into the application and apply it, run:

```sh
bin/rails decidim_content_review:install:migrations
bin/rails db:migrate
```

Run the Content Review specs with
`env -u DEBUG bundle exec rspec decidim-content_review/spec/`.

The **Documents** tab lists files attached to participant proposals, including
images. The tab count includes uploads with neither **Reviewed** nor **Fact checked**
set. Setting or clearing either status records the administrator, time, and action
in **Admin activity log**. The labels leave download access unchanged.

Before retiring the legacy document-hold override, check original uploads protected
by private notes, including `Revisado <url>` substitutions. Retain the approved
library copy, restrict or remove the original through the approved procedure, and
verify that its direct URLs are inaccessible before sharing the library link.
Private notes are retained as audit history.

## Sign-in landing

Set `ONBOARDING_SURVEY_ID` to the numeric survey ID to offer a survey after
sign-in. It must be published, open and available to the participant in their
organization. Participants who already answered go straight to the regular
landing. The **Skip survey** link goes to that landing as well. If a
participant skips, the survey can be offered again on a later sign-in.

Set `AFTER_LOGIN_PATH` to a local path to configure the landing after sign-in,
registration pending activation, or email confirmation. A path such as
`/processes` gets the current locale automatically, for example `/es/processes`.
A path starting with a configured locale, such as `/en/processes`, is used as
written. Leave the setting unset to use Decidim's default landing.
Decidim's required account steps, explicit return links, and return destinations
from protected pages take precedence. With a landing configured, public pages
visited while signed out do not override it.

## System sign-in

Set `DISABLE_SYSTEM_SIGN_IN=true` to return a 404 for the System administrator
sign-in page and form submissions at `/system/admins/sign_in`. Leave it unset
to allow System administrators to sign in. This setting leaves participant
sign-in and existing System administrator sessions available.

## Attachment scanning with ClamAV

Rails reads `WITH_ANTIVIRUS` at startup. Set it to `true` or `1` to enable scanning.
An unset or blank value, `false`, `0` or `no` disables scanning.
`Decidim::Env` ignores case but keeps surrounding spaces. All other non-blank values,
including `off`, `f` and `" false "`, enable scanning.

The supplied Docker Compose configuration defaults to `true` when the variable is unset.
To disable scanning, put `WITH_ANTIVIRUS=false` in the Compose `.env` file and
run `docker compose up -d app`. The ClamAV service still starts.

For other Docker deployments, put the app and ClamAV on the same private network.
Pass these environment variables to the app container, adjusting the endpoint as needed:

```dotenv
WITH_ANTIVIRUS=true
CLAMAV_HOST=clamav
CLAMAV_PORT=3310
```

Recreate the app container after changing its environment. With scanning enabled,
run `bundle exec rails ratonvirus:test` inside the app container to verify the connection.

## Production job queue

Production uses Sidekiq for Active Job and Redis for queue storage. Set
`REDIS_URL` to a Redis instance reachable by the web and worker processes.
`SIDEKIQ_REDIS_URL` can override that URL for Sidekiq while leaving
`REDIS_URL` for Action Cable. The worker reads its concurrency and queue list
from `config/sidekiq.yml`; recurring jobs are loaded from `config/schedule.yml`
by Sidekiq-Cron.

Run database preparation and Decidim data migrations once during deployment,
then start the web and worker processes separately. Each Sidekiq worker must
use the same application configuration and Redis URL as the web process.
`/sidekiq` is available in production to authenticated Decidim administrators.

## LibreTranslate machine translations

The app includes `Dbc::LibreTranslate`, a Decidim machine-translation service
that sends translatable fields to a LibreTranslate HTTP server. Set these
environment variables on both the web and Sidekiq containers:

| Environment variable | Required | Default | Purpose |
| --- | --- | --- | --- |
| `DECIDIM_ENABLE_MACHINE_TRANSLATION` | Yes | `false` | Enables Decidim's machine-translation feature. Set to `true`. |
| `DECIDIM_MACHINE_TRANSLATION_SERVICE` | Yes | — | Translator class Decidim loads. Set to `Dbc::LibreTranslate`. |
| `LIBRETRANSLATE_URL` | No | `http://libretranslate:5000` | Base URL of the LibreTranslate server, reachable from both containers. The app sends requests to its `/translate` endpoint. |

For example, add this to the private environment file used by the Docker
commands below:

```sh
DECIDIM_ENABLE_MACHINE_TRANSLATION=true
DECIDIM_MACHINE_TRANSLATION_SERVICE=Dbc::LibreTranslate
LIBRETRANSLATE_URL=http://libretranslate:5000
```

Run LibreTranslate separately and make sure its address is reachable from the
web and worker containers. Decidim queues translations as background jobs, so
the Sidekiq worker must use the same settings. Machine translations must also
be enabled for the relevant organization in Decidim. The connector skips
Ngäbere (`gym`), which is translated by people.

### Docker examples

Build the image and use an existing Docker network named `decidim` that can
reach PostgreSQL and Redis. Create a private environment file outside the
repository (for example, `../decidim-production.env`) containing `DATABASE_URL`,
`REDIS_URL`, `SECRET_KEY_BASE`, and any other production settings. Hosts in
these URLs must be reachable from the containers; `localhost` inside a
container refers to that container.

Prepare the database and run Decidim data migrations once before starting the
web and worker containers:

```sh
docker build -t decidim-panama .
docker run --rm --network decidim --env-file ../decidim-production.env \
  -e SKIP_MIGRATIONS=1 \
  decidim-panama bundle exec rails db:prepare data:migrate
```

The entrypoint runs database preparation and Decidim data migrations on
startup unless `SKIP_MIGRATIONS=1` is set. On a new primary database,
preparation also runs Decidim seeds, which currently fail if no organization
exists.

Run Puma and a separate jobs container:

```sh
docker run -d --name decidim-web --network decidim \
  --env-file ../decidim-production.env -e SKIP_MIGRATIONS=1 \
  -p 3000:3000 decidim-panama
docker run -d --name decidim-sidekiq --network decidim --no-healthcheck \
  --env-file ../decidim-production.env -e SKIP_MIGRATIONS=1 decidim-panama \
  bundle exec sidekiq -C config/sidekiq.yml
```

The image keeps the Puma `/up` healthcheck by default. For a Sidekiq service in
Docker Compose, disable that inherited HTTP check on the worker:

```yaml
healthcheck:
  disable: true
```

When using local file storage, mount the same persistent storage at
`/code/storage` in both containers and make it writable by UID 1000.

## Setting up the application

You will need to do some steps before having the app working properly once you have deployed it:

1. Create a System Admin user: `bin/rails decidim_system:create_admin`
1. Visit `<your app url>/system` and log in with your system admin credentials
1. Create a new organization. Check the locales you want to use for that organization, and select a default locale.
1. Set the correct default host for the organization, otherwise the app will not work properly. Note that you need to include any subdomain you might be using.
1. Fill the rest of the form and submit it.

You are good to go!

## Panamá Conecta SSO

The Panamá Conecta integration is configured when `CONECTA_CLIENT_ID`
and `CONECTA_CLIENT_TOKEN` are set. For the Panamá deployment set
`CONECTA_LOGIN_ONLY=true`, `CONECTA_VERIFICATION_ENABLED=false` and
`CONECTA_USE_EMAIL=true`. Enable the provider in the organization and include
the Panamá Conecta authorization.
Staff with dashboard access can use the unlisted `/staff/sign_in` page.
Keep password recovery and two-factor authentication available to staff.
Boolean switches accept `true` and `false`.

If `CONECTA_CLIENT_DOMAIN` is unset, the
current Decidim request host is used as the client domain. The client token is
sent to Panamá Conecta's `service-sso` endpoint and as the login `accessToken`.

| Environment variable | Required | Default | Purpose |
| --- | --- | --- | --- |
| `CONECTA_CLIENT_ID` | Yes | — | Registered client ID required by the provider configuration. |
| `CONECTA_CLIENT_TOKEN` | Yes | — | Registered `clientSecretToken`; sent in the `service-sso` JSON body and login URL. |
| `CONECTA_LOGIN_ENABLED` | No | false | Offer Panamá Conecta alongside other sign-in options. |
| `CONECTA_LOGIN_ONLY` | No | false | Enable Panamá Conecta and restrict public registration and login to it. |
| `CONECTA_VERIFICATION_ENABLED` | No | true | Allow separate verification from an existing account. Automatic verification on Conecta sign-in remains available. |
| `CONECTA_USE_EMAIL` | No | false | Create new accounts with the email from Panamá Conecta, confirmed at once. Without it, or without an email from the provider, participants enter and confirm their own. |
| `CONECTA_RETAIN_IDENTITY_ON_DELETE` | No | true | Retain the identity HMAC on deletion to prevent re-registration in this organization. Changes apply to future deletions. |
| `CONECTA_CLIENT_DOMAIN` | No | Current request host | Optional registered Decidim domain; used as OmniAuth's public host and the API request's `Referer`. |
| `CONECTA_SITE` | No | `https://qapanamaconecta.aig.gob.pa` | Panamá Conecta login site; also sent as the `Origin` header to its API. |
| `CONECTA_API_SITE` | No | `https://apiqapanamaconecta.aig.gob.pa:8443` | Base URL for the `service-sso` and user-info API requests. |
| `CONECTA_APP_TYPE` | No | `web` | Application type included in the login URL, such as `web` or `desktop`. |

Register the callback URL `<clientDomain>/users/auth/panama_conecta/callback` with Panamá Conecta.
The sign-in button uses OmniAuth's normal request route for `panama_conecta`.

Example environment configuration (keep real credentials in a private
environment file or secret manager, not in source control):

```sh
CONECTA_CLIENT_ID=your-client-id
CONECTA_CLIENT_TOKEN=your-client-secret-token
# CONECTA_LOGIN_ENABLED=true
CONECTA_CLIENT_DOMAIN=https://your-decidim-domain.example
# Panamá Conecta environment URLs:
CONECTA_SITE=https://the-panama-conecta-domain
CONECTA_API_SITE=https://the-panama-conect-api-domain
# CONECTA_APP_TYPE=web
```

The normal OmniAuth request route starts the flow. The strategy posts
`{ "clientToken": "..." }` to `/api/sso/service-sso` with JSON content and
`Accept`, `User-Agent`, `Origin`, and `Referer` headers. `Origin` is
`CONECTA_SITE`; `Referer` is `CONECTA_CLIENT_DOMAIN` when configured, or the
current Decidim request host otherwise. It uses the returned
`result.data.clientdomain` and `result.data.clienttype` in the `/sso/login` URL.
Panamá Conecta returns to the
registered callback URL with a `token` query parameter. The strategy preserves
that token exactly as it appears in the raw query string (including `+`), then
posts it as a Bearer token to `/api/user/user-info`. Decidim immediately turns
the returned cédula into a keyed HMAC marker using a key derived from its
existing `SECRET_KEY_BASE`. Keep that secret stable. The marker is the only
provider data passed to OmniAuth, plus the email (`correo_electronico`, or
`email`) when `CONECTA_USE_EMAIL` is enabled. The marker serves as the identity
UID, verification marker and authorization identifier. Missing cédulas fail
sign-in. Configure proxies and monitoring to omit query strings on callback
requests.

Participants choose a nickname and enter their own email. Until they confirm it,
signing in shows a "Check your email" page. Confirmation signs them in and returns
them to their original page. With `CONECTA_USE_EMAIL` enabled and a valid email
from Panamá Conecta, they choose only a nickname and are signed in at once. If
that email already belongs to an account in the organization, they are asked to
contact the organization. Standalone verification checks the marker without
adding a login identity.

**Callback CSRF limitation:** Panamá Conecta does not currently return the
OmniAuth `state` value, and the strategy's state comparison is disabled. This
must be resolved before production use, either by having AIG return a
per-sign-in correlation value or by reviewing a suitable alternative.

# Configuring the waas UI

Everything the UI takes: its flags, who may read, who may record, and its API. The [README](../README.md) has the basics.

## Run it

```sh
waas-ui --database-url postgres://waas:…@db:5432/waas --keys-dir /etc/waas-ui/keys --oidc-config /etc/waas-ui/oidc.yaml
```

| Flag | Variable | |
| --- | --- | --- |
| `--port`, `-p` | `WAAS_UI_SERVE_PORT` | The port served: `8080` (the default), `:8080` or `host:8080` |
| `--database-url` | `WAAS_UI_DATABASE_URL` | The PostgreSQL database, `postgres://...`. Without one, deliveries are kept in memory and lost when it stops |
| `--keys-dir` | `WAAS_UI_KEYS_DIR` | A directory of API keys (below) |
| `--oidc-config` | `WAAS_UI_OIDC_CONFIG` | The OIDC issuers whose tokens are trusted (below) |
| `--login-config` | `WAAS_UI_LOGIN_CONFIG` | The providers people sign in with to read (below). Without it, reading is open |
| | `WAAS_UI_SESSION_KEY` | The key sessions are signed with, 32 characters or more. Without it, a random one: everyone signs in again when the UI restarts |

At least one of `--keys-dir` and `--oidc-config` is required. `/healthz` answers while the process runs; `/readyz` once the database answers.

## Who may read

With `--login-config`, people sign in to read: a page with a button per provider, like Argo CD's, then their name and **Sign out** at the top. GitHub admits members of the orgs or teams listed; any OpenID Connect provider (GitLab, Google, Keycloak, Microsoft Entra, Okta) admits those whose ID token carries the claims listed.

```yaml
url: https://waas.example.com # where providers send people back to
sessionHours: 12 # how long a sign-in lasts; 12 by default
providers:
  - name: github
    title: GitHub
    type: github
    clientID: Ov23li...
    clientSecretEnv: WAAS_UI_LOGIN_GITHUB_CLIENT_SECRET
    orgs: [acme] # and/or teams: [acme/platform]
  - name: gitlab
    title: GitLab
    type: oidc
    issuer: https://gitlab.com
    clientID: 0a1b...
    clientSecretEnv: WAAS_UI_LOGIN_GITLAB_CLIENT_SECRET
    claims:
      groups_direct: [acme/platform] # a claim is one of the values, or a list holding one
```

- Make an OAuth application at each provider with the callback `<url>/auth/callback/<name>`: `https://waas.example.com/auth/callback/github`. GitHub's asks for `read:org`, to see private memberships too.
- `clientSecretEnv` names the environment variable holding the application's secret, so the file holds none; the chart sets them from `clientSecret`.
- `orgs`/`teams` (GitHub) and `claims` (OIDC) are required: without them, anyone with an account there could read. For OIDC, `scopes` asks for more than `profile` and `email`, such as `groups`.
- GitHub Enterprise Server: `url: https://github.example.com`.

A session is a signed, `HttpOnly` cookie; signing in uses a state, PKCE and a nonce. Signing in only reads: pipelines still record with keys and tokens, below, and `/api/record` takes no session.

Without `--login-config`, reading is open: put it behind what guards your other internal tools (an identity-aware proxy, oauth2-proxy, your ingress' authentication).

## Who may record

Writing is guarded by the UI: a pipeline sends `Authorization: Bearer` with an API key or its CI's OIDC token. Each record keeps who wrote it, `key:<name>` or `<issuer>:<repository>`.

### API keys

`--keys-dir` is a directory with one file per key: the file's name is the key's name, its content the key. That is how a Kubernetes Secret mounts, so keep the keys in your secret store and sync them to a Secret (External Secrets, for example):

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: waas-ui-keys
stringData:
  acme-deliveries: <a long random key>
  gitlab-acme: <another>
```

The directory is read again every 10 seconds, so keys change without a restart:

- **Add** a key: a new entry. Hand it to the pipelines as `WAAS_API_KEY`.
- **Rotate**: add the new key, change `WAAS_API_KEY`, then remove the old one.
- **Revoke**: remove the entry.

A key can only record deliveries.

### OIDC tokens

With OIDC there is no key to keep: GitHub Actions and GitLab give each job a signed token naming its repository, and the UI checks it against the issuer's published keys. `--oidc-config` lists the issuers trusted, and which of their tokens:

```yaml
issuers:
  - name: github
    url: https://token.actions.githubusercontent.com
    audience: waas
    claims:
      repository_owner: [acme]
  - name: gitlab
    url: https://gitlab.example.com
    audience: waas
    claims:
      namespace_path: [acme, acme/platform]
```

- `audience` is the `aud` the token must carry: `waas`, the one `waas deliver` asks for, whatever the CI.
- `claims` is required: each claim listed must have one of its values. Without it, any repository on the issuer could record.
- `identity` names the claim that says who wrote a record; by default `repository` (GitHub), then `project_path` (GitLab), then `sub`.

On the pipeline's side:

- **GitHub Actions:** nothing to do; waas's workflow already has `id-token: write`. Leave `WAAS_API_KEY` unset and the token is sent.
- **GitLab:** the delivery jobs declare `WAAS_API_ID_TOKEN` with `aud: waas`; leave `WAAS_API_KEY` unset.
- **Anywhere else:** set `WAAS_API_ID_TOKEN` to a token your CI issues, or use a key.

A key, when set, is sent instead of a token.

## The API

| | |
| --- | --- |
| `POST /api/record` | Records a delivery, as `waas deliver` sends it. `environment`, `service` and `status` (`success`, `failure` or `cancelled`) are required. `vulnerabilities`, the image scan's findings, is optional. A record is at most 4 MiB. It answers with the record and `url`, this UI's page for the service in its environment, at the address the request came to (`X-Forwarded-Proto` and `X-Forwarded-Host` behind a proxy), which `waas deliver` links. Write-only: the one path pipelines need, so it can skip the guard in front of reading (see the chart's `ingress.record`) |
| `GET /api/deliveries` | Deliveries, newest first. `environment`, `service`, `status`, `since` (`24h`, `7d`, `30d` by default, or `all`), `limit` (500 by default) and `offset` (how many of the newest to skip: a page's start); `q` searches the service, environment, who triggered it and the commit, any part, in any case. `X-Total-Count` is how many match, every page |
| `GET /api/summary` | Counts, success rate, average duration, deliveries per day and per service, for the same filters |
| `GET /api/current` | Each environment's latest successful delivery of each service |
| `GET /api/me` | Who reads: `{"login": false}` without sign-in; the user, or a 401 with the providers to sign in with |

With sign-in, the `GET` paths but `/api/me` answer `401 {"error": "sign in to read", "login": true}` without a session.

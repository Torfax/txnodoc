# txnode

An authorization server you run yourself, the open profile it implements, and a suite that tests any implementation
of that profile.

It is for whoever has no identity provider of their own: a person, a small organization. With an authority of their
own they get three things.

1. **Their services talk without shared secrets**, with tokens any standard verifier accepts.
2. **Two owners who never met approve each other with one act each**, with no registry in between.
3. **A person gives her AI agent an access smaller than her own**, approves it by signing in, and every token says who
   is acting for whom.

None of it is a new protocol. It is a profile: which existing standards, with which options, so that the authority,
the caller and the receiver can each be replaced by software that never heard of this project.

> **Status: draft, not published.** The name of the profile is undecided. Everything here was written and tested by
> the same people; what that leaves unproven is listed [below](#what-is-not-proven).

## What is in this repository

| | What it is |
|---|---|
| [`profile/profile.md`](profile/profile.md) | The profile. About a dozen pages, CC BY 4.0. Each section was written after its tests passed against software from outside |
| [`suite/`](suite/) | The suite. It is given URLs, a caller's identifier and its key, and uses nothing else from here. Run it against your own implementation |
| [`packages/authority`](packages/authority) | The core of the reference implementation: issuing tokens, access, acting for the owner. No HTTP and no storage of its own |
| [`packages/cli`](packages/cli) | `torfax authority …`: the authority as a program. SQLite, its own CA, one folder, no server to keep running elsewhere. With it, the vault that keeps each service's secrets |
| [`packages/server`](packages/server) | What a service imports: `Receiver` to accept tokens, `ServiceCaller` to ask for them |
| [`interop/`](interop/) | The evidence. Each test puts software from outside in one role |
| [`docs/adr/`](docs/adr/README.md), [`docs/work.md`](docs/work.md) | The decisions and the working log, in Spanish |

The same packages are also the SDK and the command of Torfax Platform, a product built on this. That is a separate
subject: [docs/con-platform.md](docs/con-platform.md).

## The standards

| For | Standard |
|---|---|
| Access tokens | RFC 9068 (JWT access tokens), signed with ES256 |
| What a token is for | RFC 8707 (`resource`) |
| How a caller authenticates | RFC 7523 `private_key_jwt`, with the issuer as audience. No shared secrets |
| Finding an issuer and its keys | RFC 8414, OpenID Connect Discovery, RFC 7517 |
| How a receiver answers | RFC 6750, RFC 9728 |
| Between owners | OAuth Identity and Authorization Chaining Across Domains: RFC 8693 and RFC 7523 §2.1 |
| The owner approves by signing in | OpenID Connect, code flow with PKCE, `max_age=0` |
| Asking the owner | OpenID CIBA, poll mode |
| Who acts, and with what detail | RFC 8693 `act`, RFC 9396 `authorization_details` |
| A person of an organization consents | OAuth 2.1 authorization code with PKCE, client ID metadata documents, RFC 9207, RFC 7009 |

Where the profile departs from one of them, or declares a convention none defines, it says so in the section, and its
appendix lists them all.

## Try it

Node.js 18.17 or later. Until the packages are published, build them here:

```bash
npm install
npm run build
alias torfax="node $PWD/packages/cli/dist/index.js"
```

**An authority, and a caller.**

```bash
torfax authority init --use                     # one folder: SQLite, a signing key, a CA
torfax access register billing --key-out billing.jwk
torfax access grant --to billing --on https://reports.example/api --actions read
torfax authority serve                          # https://localhost:47091, TLS with its own CA
torfax authority ca --out ca.pem                # what its callers and receivers trust
```

`billing.jwk` is the caller's private key. The authority keeps only the public half.

**The caller asks for a token.** Any OAuth client can: `client_credentials`, `private_key_jwt`, and `resource`. From
Node:

```js
const { ServiceCaller } = require('@torfax/server');

const billing = new ServiceCaller({
  authority: 'https://localhost:47091',
  clientId: 'billing',
  privateJwk: JSON.parse(fs.readFileSync('billing.jwk', 'utf8')),
  ca: fs.readFileSync('ca.pem', 'utf8'),
});
const { accessToken } = await billing.token({ resource: 'https://reports.example/api' });
```

**The receiver accepts it.** Any verifier of JWT access tokens can: HashiCorp Vault and the Kubernetes API server do,
given only the issuer URL. From Node:

```js
const { Receiver, ReceiverProblem } = require('@torfax/server');

const receiver = new Receiver({
  resource: 'https://reports.example/api',
  issuers: [{ issuer: 'https://localhost:47091', ca: fs.readFileSync('ca.pem', 'utf8') }],
});

// in the request handler
try {
  const who = await receiver.receive({ method: req.method, url: req.url, headers: req.headers }, { scope: ['read'] });
  // who.clientId, who.issuer, who.scope; who.person and who.actors when someone acts for a person
} catch (error) {
  if (!(error instanceof ReceiverProblem)) throw error;
  res.writeHead(error.status, { 'www-authenticate': error.challenge }).end(JSON.stringify(error.body()));
}
```

The list of issuers is all the receiver is told. A token from any other issuer is rejected without contacting it.

**Between owners.** The neighbour runs its own authority. Each owner acts once, in their own terminal:

```bash
# the caller's owner: billing may go to the neighbour's authority
torfax access grant --to billing --on https://authority.neighbour.example --actions read

# the neighbour: approve that authority, then say what its caller may do here
torfax access trust https://localhost:47091 --ca their-ca.pem
torfax access grant --to billing --of https://localhost:47091 --on https://sports.neighbour.example/api --actions read
```

```js
const token = await billing.tokenAt({ issuer: 'https://authority.neighbour.example' }, { resource: 'https://sports.neighbour.example/api' });
```

The neighbour's service keeps trusting only the neighbour's authority.

**A workload in a cluster.** It has no key of its own; it has the identity its cluster gives it. The cluster is an
issuer the authority approves like another authority, and the workload presents its service account token as the
grant. The token has to be for the authority and short-lived: a projected volume says so.

```yaml
volumes:
  - name: authority-token
    projected:
      sources:
        - serviceAccountToken:
            path: token
            audience: https://authority.example   # the authority's issuer identifier
            expirationSeconds: 600                # the most a grant may live; the kubelet renews it
```

```bash
torfax access trust https://cluster.example --ca cluster-ca.pem
torfax access grant --to system:serviceaccount:default:billing --of https://cluster.example --on https://erp.example/api --actions read
```

The authority reads the cluster's metadata and keys to approve it, so the cluster has to let them be read without
credentials: in Kubernetes, the `system:service-account-issuer-discovery` role bound to `system:unauthenticated`. The
token a pod mounts by default is for the cluster's own API and lives an hour or more; it is not accepted.

**Acting for the owner.** The authority has no accounts. It can have an owner: a person, known by the identity
provider she chose.

```bash
torfax authority owner set --idp https://idp.example/realms/home --client-id my-authority
```

From then on, whatever changes who may obtain what needs her to sign in at that moment. A "yes" typed in the terminal
is not enough. Her agent asks, and waits:

```js
const request = await agent.askOwner({
  loginHint: 'ana@example.org',
  resource: 'https://erp.example/accounts',
  scope: ['read'],
  message: 'Reconcile November',
});
const token = await request.wait();   // resolves when she approves
```

```bash
torfax pending                         # she reads the request as the authority stored it
torfax pending approve <uid> --expires 7d
```

The token names her in `sub`, the agent in `act`, and carries what she approved. The agent can exchange it for a
narrower one; it cannot get a wider one.

An authority can have several owners, all from the same identity provider, and any of them approves. Adding one takes
two sign-ins: an owner approves, then the new one signs in. What an owner approved for herself goes when she is
removed. If no owner can sign in any more, whoever controls the machine recovers the authority, and it says so:

```bash
torfax authority owner add
torfax authority owner remove <owner>
torfax authority recover --confirm <domain>   # no owner from then on; recorded, and shown in its status
```

**Acting for a person of an organization.** The authority can also name a people provider, and act for anyone it
authenticates, still with no accounts. A caller nobody registered presents itself with its client ID metadata
document, and gets at most what was opened to all such callers, or to its own document when one was named:

```bash
torfax authority people set --idp https://idp.example/realms/club --client-id the-authority
torfax access grant --unregistered --on https://erp.example/api --actions read,write
torfax access grant --document https://agent.example/client.json --on https://erp.example/api --actions read,write,export
```

Any OAuth client that speaks the authorization code with PKCE asks at `/oauth/authorize`. The person reads the act on
the authority's page, chooses, and only then signs in at the provider. The token is the same as above, with her in
`sub` and the caller in `act`. A caller with no key gets a refresh token that rotates.

The owner can say who those people are: only its owners, or those whose ID token meets conditions. She can also let a
caller she registered ask for a person, with its redirect URIs and a grant **for people** that caps what it may ask:

```bash
torfax authority people set --idp https://idp.example/realms/club --client-id the-authority --where groups=staff
torfax access redirect-uri add erp-web https://erp.example/callback
torfax access grant --to erp-web --for-people --on https://erp.example/api --actions read,write
```

A person who does not meet the condition is told so on the page, and the caller gets `access_denied`. The registered
caller redeems the code with its key, and its refresh token does not rotate.

**How the receiver recognizes the person.** The token names her by her provider's issuer and her `sub`. A system that
knows its people by their e-mail says so in its RFC 9728 metadata (`identity_claims_supported`), and the owner opens
those claims for that resource. From then on the token carries them, with their ID Token names; the e-mail and the
phone number only when the provider verified them. Before signing in, the person reads what the system will learn of
her, and that the caller sees it too.

```bash
torfax access identity https://erp.example/api               # what it recognizes people by, and what is open
torfax access identity https://erp.example/api --open email
```

The reference receiver publishes it with `identityClaims: ['email']` and hands the verified e-mail to the application
in `received.identity`. Recognize her by it the first time, and by her issuer and `sub` after that: an address can
change hands, a `sub` cannot.

If a signing key leaks: `torfax token rotate --compromised`. The authority signs with a new key at once and stops
publishing the old one.

## A service keeps one secret: its key

The profile removes the secrets two services share. A service still needs others to run: a database URL, an API key,
the client secret another server gave it to sign people in. Those live in one place, the authority's vault, and are
lent to the service that presents its key. This is part of txnode, not of the profile.

```bash
torfax env import backend/.env                  # the names go into the vault; you see names, never a value
torfax env lend billing --names DATABASE_URL,PAYMENTS_API_KEY
torfax env lend billing --mint DATABASE_URL --role app_rw --ttl 30d   # or a credential of its own, made from yours
```

The service starts with nothing on disk but its key:

```bash
torfax env exec --as billing --key billing.jwk -- node server.js
```

It asks the authority for a token with its key, opens what was lent to it, and runs with the values in memory. There
is no `.env` to copy between machines, and withdrawing the loan (`torfax env withdraw billing`) stops the next start.
With `--mint`, the service never receives your credential: the authority creates a PostgreSQL role for it, a member of the
role you named, with an expiry, and drops it when the loan is withdrawn.

### In a deployment

A deployment that works this way has three parts, and no secret in a file:

| Part | What it is |
|---|---|
| The authority | `torfax authority serve`, with the vault. One per deployment |
| The preparation | what the operator does once: an entry with its key for each service, and what each one needs, stored in the vault and lent to it |
| Each service | started by `torfax env exec --as <service> --key <its key> -- <its command>`. On disk it has its key, and nothing else |

[`Dockerfile`](Dockerfile) builds the `torfax` command as an image (`docker build -t torfax .`). It serves the
authority, and it is what starts each service: a service runs it from its own image, or mounted read-only from a volume
filled with `/opt/torfax`. It needs Node.js 22 where it runs.

What the operator does once, on the machine of the authority:

```bash
torfax authority init --protect systemd           # the vault key, encrypted with the machine's key and its TPM 2.0
torfax authority ca --out ca.pem                  # public: who talks to the authority trusts this
torfax access register billing --key-out billing.jwk
torfax env import billing.env --repo github.com/you/billing
torfax env lend billing --repo github.com/you/billing
```

And the two services, as Compose would run them:

```yaml
services:
  authority:
    image: torfax
    command: ["authority", "serve", "--host", "0.0.0.0", "--port", "4443", "--url", "https://authority:4443"]
    environment: { TORFAX_BASE_URL: local, TORFAX_CONFIG_DIR: /authority/config }
    volumes:
      - authority:/authority          # the sealed vault
      - machine:/var/lib/systemd      # the machine's key: without it the vault does not open

  billing:
    image: your-billing
    entrypoint: ["torfax", "env", "exec", "--as", "billing", "--key", "/run/key/billing.jwk",
                 "--authority", "https://authority:4443", "--ca", "/run/ca/ca.pem", "--"]
    command: ["node", "server.js"]
```

`--protect systemd` uses `systemd-creds`, which Linux has for this: the key of the vault is encrypted with the machine's
key, which only root reads, and with its TPM 2.0 when there is one. On Windows the default is DPAPI. `--protect archivo`
leaves it in a file with no protection, for development.

A service does not start while the authority is down; what was already running keeps running.

## A caller that cannot sign: an API key

A system that will not sign an assertion still gets in, and the services it calls still see the token of §1.4. The
authority gives it an **API key** ([§8 of the profile](profile/profile.md#8-a-caller-that-cannot-sign)). It is the last
resort: it travels with every request, so it opens only what that caller was granted and never goes to another
authority. If the system can sign, register it with its key; if it runs where it is given an identity, let it present
that.

```bash
torfax access register reports --api-keys                    # a caller with no key
torfax access grant --to reports --on https://api.example --actions read
torfax access api-key create reports --expires 90d           # shown once: txk_…
torfax access api-key list reports                           # when each was used, never its value
torfax access api-key revoke <id>                            # the next request with it is refused
```

Creating and withdrawing one asks for the owner's presence, like any act of §4.2.

**A system that can do OAuth with a client secret** asks for its token with the API key as the secret, with
`client_secret_basic` or `client_secret_post`, and needs nothing else:

```bash
curl -u "reports:$API_KEY" -d grant_type=client_credentials -d resource=https://api.example https://authority.example/oauth/token
```

**A system that can only send a header** goes through the gate, which stands in front of the service. It takes
`Authorization: Bearer <API key>`, or the API key as the password of Basic, and passes the request on with the caller's
token in its place. The API key never reaches the service. What is not an API key —a token of the profile, or nothing—
passes as it came, so the same address serves both kinds of caller.

```bash
torfax authority gate --resource https://api.example --to http://127.0.0.1:8080 --port 443
```

That gate passes the whole request through the authority, which is fine for trying it and for small deployments. In
production let the proxy you already run ask the authority before passing each request: only the headers go to the
authority. It answers at `<issuer>/oauth/gate?resource=<resource>` (with `torfax authority serve`), with any method:
200 and the `Authorization` the request continues with, or the refusal with its challenge.

nginx, with `auth_request`:

```nginx
location / {
    auth_request /_gate;
    auth_request_set $gate_authorization $upstream_http_authorization;
    proxy_set_header Authorization $gate_authorization;
    proxy_buffering off;                              # a response written little by little (SSE) goes as it is written
    proxy_pass http://127.0.0.1:8080;
}
location = /_gate {
    internal;
    proxy_pass https://authority.example/oauth/gate?resource=https%3A%2F%2Fapi.example;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header X-Original-URI $request_uri;     # so an API key in the query is refused too
    proxy_ssl_trusted_certificate /etc/nginx/authority-ca.pem;
    proxy_ssl_verify on;
}
```

nginx passes on only a 401 or a 403 from the pre-request. The gate's 400 (an API key where it does not go) and 429
reach the caller as a 500: the request does not pass, and the status is nginx's.

Caddy, with `forward_auth`:

```caddy
api.example {
    forward_auth https://authority.example {
        uri /oauth/gate?resource=https%3A%2F%2Fapi.example
        copy_headers Authorization
        transport http {
            tls_trust_pool file /etc/caddy/authority-ca.pem
        }
    }
    reverse_proxy 127.0.0.1:8080
}
```

Traefik's ForwardAuth takes the same address and `authResponseHeaders: [Authorization]`; Envoy's `ext_authz`, over
HTTP, the same path and `allowed_upstream_headers` with `Authorization`. The nginx one is in
[`interop/con-una-clave.mjs`](interop/con-una-clave.mjs), and runs when Docker does; the others have not been run.

`error_description`, in every OAuth error and in every challenge, is in English and in the characters RFC 6749 §5.2
allows: it is for the developer of the caller. What a person reads —the command, the authority's pages— is in Spanish.

## Test against a real authority

A program that asks for tokens or receives them does not need a fake authorization server for its tests: the
authority is installable, and `torfax authority try` serves a new one, with the same code as any other, in a temporary
folder it deletes when it stops. It registers the callers you declare —with a new key whose private half it leaves in
a file, or with the public key you give it—, grants them what you say, listens on 127.0.0.1 on a free port and prints
one JSON line: `issuer`, `token_endpoint`, `jwks_uri`, `ca`, `ca_file`, `entries` (each one's `key_file` and `kids`),
`dir` and `pid`. It stops with Ctrl+C or SIGTERM, or with `--stdin` when its standard input closes.

```bash
npx torfax authority try --entry billing --on https://api.example --actions read
```

From Node, `@torfax/cli/testing` starts it for you. It is a development dependency; the code under test imports
nothing from Torfax:

```js
import { readFileSync } from 'node:fs';
import tls from 'node:tls';
import { tryAuthority } from '@torfax/cli/testing';
import { createRemoteJWKSet, importJWK, jwtVerify, SignJWT } from 'jose';

const authority = await tryAuthority({ entries: [{ id: 'billing', grants: [{ on: 'https://api.example', actions: ['read'] }] }] });
tls.setDefaultCACertificates([...tls.getCACertificates('default'), authority.ca]);  // its CA is its own

// The caller: private_key_jwt (RFC 7523) and the resource it asks for (RFC 8707).
const key = JSON.parse(readFileSync(authority.entries.billing.keyFile, 'utf8'));
const assertion = await new SignJWT({}).setProtectedHeader({ alg: 'ES256', typ: 'client-authentication+jwt', kid: key.kid })
  .setIssuer('billing').setSubject('billing').setAudience(authority.issuer)
  .setIssuedAt().setExpirationTime('1m').setJti(crypto.randomUUID()).sign(await importJWK(key, 'ES256'));
const answer = await fetch(authority.tokenEndpoint, { method: 'POST', body: new URLSearchParams({
  grant_type: 'client_credentials', resource: 'https://api.example', scope: 'read',
  client_assertion_type: 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer', client_assertion: assertion }) });
const { access_token } = await answer.json();

// The receiver: RFC 9068, with the keys the issuer publishes.
const { payload } = await jwtVerify(access_token, createRemoteJWKSet(new URL(authority.jwksUri)),
  { issuer: authority.issuer, audience: 'https://api.example', typ: 'at+jwt' });

await authority.stop();
```

`authority.torfax([...])` administers it while it runs (`['access', 'grant', …]`), and other languages read the JSON
line the same way. It does not open an authority that exists, keeps nothing and says so when it starts: it is not a
way to loosen a real one.

**What a receiver you wrote has to accept for this.** The issuer is `https://localhost:<port>`, and its certificate is
signed by the authority's own CA, which no system trusts. Approving an issuer is naming its identifier and, when its
certificate is not publicly trusted, its CA ([§2.1 of the profile](profile/profile.md#21-approved-issuers)): a receiver
that can only trust the system's CAs cannot approve this one, nor an authority in production that has its own. In a
test, Node 22.19 or later adds it as above, `NODE_EXTRA_CA_CERTS=<ca_file>` does for a process started after, and
`jose` takes a `customFetch`. `--http` (`{ http: true }`) serves it without TLS, and then its issuer is `urn:uuid:…`,
not a URL: a receiver that compares `iss` as a string and takes the keys from `jwks_uri` works, a client that follows
RFC 8414 to the letter does not, and either way it is outside the profile (§1.1).

## Test an implementation

```bash
node suite/run.mjs my-deployment.json
```

[`suite/README.md`](suite/README.md) says what to put in the file. The suite prints, for every MUST it can observe,
whether your implementation met it, and ends with what that means for each role. Run it against an authorization
server that does not know the profile and it tells you whether a receiver of the profile can accept its tokens.

## The evidence

Run on 2026-12-06. Each test starts what it needs and stops it; some need Docker, `openssl` or a Vault binary.

| Test | Software from outside | Result |
|---|---|---|
| [`interop/suite.mjs`](interop/suite.mjs) | the suite against the reference implementation, and against Keycloak | 169 passed and none failed; Keycloak met the 15 checks of an issuer a receiver can approve, and failed 10 as an authority of the profile |
| [`interop/receptor-python.mjs`](interop/receptor-python.mjs) | the suite against a receiver written in Python from the profile alone | 21 of 21 |
| [`interop/vault.mjs`](interop/vault.mjs) | HashiCorp Vault verifies the tokens | 22 of 22 |
| [`interop/kubernetes.mjs`](interop/kubernetes.mjs) | the Kubernetes API server, given only the issuer URL | 8 of 8 |
| [`interop/keycloak.mjs`](interop/keycloak.mjs) | Keycloak as an issuer the receiver approved | 16 of 16 |
| [`interop/entre-duenos.mjs`](interop/entre-duenos.mjs) | Keycloak as the authority of either owner (`CON_KEYCLOAK=1`) | 34 of 34 |
| [`interop/identidad-del-lugar.mjs`](interop/identidad-del-lugar.mjs) | a Kubernetes cluster (k3s) as the issuer of a workload's identity: its service account token is the grant | 23 of 23, waiting for a token of the cluster to expire |
| [`interop/persona.mjs`](interop/persona.mjs) | Keycloak as the owner's identity provider | 13 of 13 |
| [`interop/varias-duenas.mjs`](interop/varias-duenas.mjs) | Keycloak as the provider of several owners; the authority recovered from its machine | 29 of 29 |
| [`interop/por-cuenta.mjs`](interop/por-cuenta.mjs) | a certified OAuth client library as the agent; Vault reads `act` | 27 of 27 |
| [`interop/por-una-persona.mjs`](interop/por-una-persona.mjs) | a certified OAuth client library with its client ID metadata document; Keycloak as the people provider; the suite's section 7 | 66 of 66 |
| [`interop/las-personas.mjs`](interop/las-personas.mjs) | a certified OAuth client library as a caller the authority registered, with its key; Keycloak as the people provider, saying each person's groups | 36 of 36 |
| [`interop/reconocer-a-la-persona.mjs`](interop/reconocer-a-la-persona.mjs) | a receiver written with a JOSE library and nothing of this repository, which knows its people by e-mail address; Keycloak giving each client its own `sub` | 20 of 20 |
| [`interop/con-una-clave.mjs`](interop/con-una-clave.mjs) | a certified OAuth library with an API key as its client secret, both methods; a receiver written in Python from the profile alone, and one in Node with `jose` answering with server-sent events, behind the gate; nginx with `auth_request` in front, asking the gate; the suite's section 8 | 35 of 35, waiting for a key to expire (`SLOW=1`) |
| `deployer`: `full/workloads/torfax/local/cliente-mcp.mjs` (outside this repository) | the official MCP SDK as the client, with its own OAuth and a client ID metadata document, against an MCP server built without this repository; Keycloak as the people provider | 17 of 17 on 2026-11-30. The SDK does not check `iss` or `state` on the return, refreshes instead of asking when a tool needs a wider scope, and cannot take an error sent to the redirect: see §7.9 of the profile |

The suite's numbers are from a run told to wait for a token to expire (`SLOW=1`). The repository's own tests,
`npm test` on Node 22, on Windows: 515 of 517; the two left out need a PostgreSQL database and `systemd-creds`.

## What is not proven

- **Nobody from outside has implemented it.** The reference implementation works with Vault, Kubernetes, Keycloak and
  a certified client library. One role has a second implementation: a receiver in Python, written by an AI agent that
  was given only the profile, passes the suite. That is evidence that section 2 can be followed. It is not a person
  from outside doing it, and the other roles have one implementation each.
- **The profile has had one cold reading**, by a reviewer that had not seen the code. It changed the text in some
  thirty places. It has not been read by the people who write the standards it profiles.
- **Presence protects the act, not the storage.** A program running as the owner's operating-system user can write the
  authority's folder directly. The authority has to run where such a program cannot write; that is not built.
- **The owner who signs in does not see the act** unless she is the one running the command. A person of the
  organization does: she consents on the authority's page, and sees and withdraws there what she approved (§7). The
  owner's own acts are not on that page yet.
- **No MCP client with a user interface was tested.** The official MCP SDK connects with its client ID metadata
  document; the applications people use were not tried. That needs an authority reachable from the internet.
- **One identity provider family.** The owner and the people of an organization signed in through Keycloak, and in one
  deployment through Ory Hydra. The large public providers were not tried.
- **No verifier in a public cloud was tested.** That needs an issuer reachable from the internet with a publicly
  trusted certificate.

## Licenses

The code is Apache-2.0 ([LICENSE](LICENSE)). The text of the profile is CC BY 4.0.

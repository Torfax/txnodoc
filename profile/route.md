# Route — working draft

**Status:** draft 3, 2026-12-29. A companion of [the profile](profile.md), whose terms, key words and
two general rules (errors, clocks) it uses. An authority of the profile MAY leave this document out.
**License of this text:** CC BY 4.0 ([LICENSE](LICENSE)).

Something listens on a private network: an API, a database, anything over TCP. Whoever needs it is elsewhere and cannot
reach it. A program on that network, the **node**, calls out to the authority and stays connected. Another caller asks the
authority for a connection to a destination, and the node opens it from its side.

A **route** is one destination through one node. The owner of the authority grants it like any other access, to a program
or to people. Neither the authority nor the node understands what goes through, unless the owner stored a credential for
that destination: then the authority uses it for whoever may (§4), and nobody receives it.

```
caller                       authority                        node             destination
  |                             |<--- connect-listen ----------|                    |
  | GET /nodes/site/tcp/h/p     |                              |                    |
  |   Upgrade: connect-tcp      |                              |                    |
  |---------------------------->|---- connection request ----->|---- TCP connect -->|
  |                             |<--- connect-accept ----------|                    |
  |<----- 101 ------------------|                              |                    |
  |<================== bytes, in capsules ====================>|<====== bytes =====>|
```

If the destination can be called, call it. If the program on the private network already calls you, answer it then. If
neither can call the other, see [delivery.md](delivery.md).

## 1. Resources and access

| Who | Resource (RFC 8707) | Scope | Who gives it |
|---|---|---|---|
| Caller | `<issuer>/nodes/<node>/tcp/<host>/<port>` | `route.open`: connect | a grant, made by the owner of the authority |
| Caller | the same | `route.use`: enter with the stored credential (§4) | a grant |
| A person's program | the same, or `<issuer>/nodes` for all of hers | `route.open`, `route.use` | a grant to people, and her approval |
| The same | `<issuer>/nodes` | `route.list`: see every route, and open none (§3) | a grant to people, and her approval |
| Node | `<issuer>/nodes` | `route.carry` | nobody: every registered caller has it, and it carries only what was granted through it |

- `<node>` is the node's `client_id`, or the name the host of the authority gives to a machine it already has connected
  (below). `<host>` is a name or an address as the node sees it, in lower case, without
  brackets, percent-encoded (RFC 3986 §2.1); `<port>` is decimal. An authority MUST compare routes in that form.
- The token is one of the profile's, asked for as in §1.6 of the profile, or with an API key (§8.2 of the profile), and is
  presented as RFC 6750 §2.1 says. Refusals carry the challenge of §2.4 of the profile, never 407.
- A caller MAY belong to another authority, which the owner approved (§3 of the profile). A node is always registered at
  the authority it connects to.
- The host of an authority MAY carry routes over machines it already has connected by other means, instead of §5. It says
  which ones; a registered caller with the same name wins. Nothing else changes for the caller: the address, the grant,
  the checks and the cut are the same.
- A token bound to a key (RFC 9449) MUST be refused with `invalid_token` when it is presented as a bearer token.
- The authority MUST check the grant, not only the token, when a connection is opened, and MUST keep checking while it
  lives. When the grant or the node is withdrawn it MUST cut the connection. This implementation looks every 5 seconds.

An authority that does this publishes `nodes_endpoint` in its metadata (§1.2 of the profile), with the value
`<issuer>/nodes`, and the RFC 9728 document of each resource, whether or not the route exists. The URI template of
connect-tcp for a node is `<issuer>/nodes/<node>/tcp/{target_host}/{target_port}`.

### 1.1 People

- The owner grants a route to people by a condition on what the people provider says of them (§7.1 of the profile), such
  as `groups` containing `support`, or a verified `email`. The authority keeps no list of people.
- A program obtains the token as in §7 of the profile, for one route or for `<issuer>/nodes`, which stands for every route
  she has. The authority MUST issue only the scopes she has on what was asked, MUST answer `access_denied` when she has
  none, and MUST tell her so on its page.
- What the provider said is known only when she signs in. The authority keeps it with her approval and MUST NOT keep the
  approval alive for more than 24 hours: she signs in again, and whoever left the organization no longer can.
- A program that is not the authority's own acts on people's routes only if the owner allowed that program to (§7.2 of the
  profile), with a grant on `<issuer>/nodes`. That grant gives it no route.
- For a terminal, the authority MAY serve a client ID metadata document of its own at `<issuer>/oauth/terminal`: a public
  client (RFC 8252) with a loopback redirect URI, which may ask for routes and nothing else. No grant is needed for it.

## 2. Opening

As in draft-ietf-httpbis-connect-tcp-18, over HTTP/1.1:

```http
GET /nodes/site/tcp/10.0.0.5/5432 HTTP/1.1
Host: authority.example
Connection: Upgrade
Upgrade: connect-tcp
Capsule-Protocol: ?1
Authorization: Bearer <token>
```

- The authority MAY send `100 Continue` first. It answers `101` once the node is connected to the destination.
- After `101`, both directions carry capsules (RFC 9297): `DATA` (0x08) with bytes, and `FINAL_DATA` (0x09) for the end of
  that direction. A capsule SHOULD NOT carry more than 64 KiB and MUST NOT carry more than 1 MiB. Unknown capsules are
  ignored.
- A connection that closes without `FINAL_DATA` was cut. Whoever reads MUST NOT take what arrived as complete.
- For a network that lets no other upgrade through, the same request MAY be made with WebSocket (RFC 6455), with
  `connect-tcp` as the subprotocol and the capsules in binary messages.

| Status | When | `Proxy-Status` (RFC 9209) |
|---|---|---|
| 401, 403 | no valid token; no grant | |
| 403 | the node does not allow that destination | `destination_ip_prohibited` |
| 426 | the request did not ask for an upgrade, and the route has no HTTP credential | |
| 502 | the destination refused, or its name was not found | `connection_refused`, `dns_error`, … |
| 503 | the node is not connected, or carries as many as it can | `destination_unavailable`, `connection_limit_reached` |
| 504 | the destination did not answer in time | `connection_timeout` |

## 3. Seeing what can be reached

`GET <issuer>/nodes`, with a token for it or for one route:

```json
{ "routes": [{ "resource": "https://authority.example/nodes/site/tcp/10.0.0.5/22", "node": "site", "host": "10.0.0.5",
  "port": 22, "actions": ["route.use"], "connected": true, "credential": { "kind": "ssh", "user": "operator" } }],
  "complete": false }
```

It lists what the caller, or the person it acts for, has today. `credential` appears to whoever has `route.use`, and never
carries a secret.

The owner MAY also let a person, or a group, see everything: a grant of `route.list` on `<issuer>/nodes`, which gives no
route. For her the list also carries every other route that was given to someone or has a stored credential, with an empty
`actions` and its `credential`, and `complete` is `true`. A program that acts on people's routes (§1) MAY ask for
`route.list` with a token for `<issuer>/nodes`; it adds nothing for a person who was not given it. On `<issuer>/nodes` the
owner gives a person nothing else: `route.open` and `route.use` are given route by route.

## 4. Using a stored credential

The owner MAY store a credential for a route. Whoever has `route.use` enters with it and never receives it. The authority
MUST use only the ways below, which are the ones of each protocol, and MUST refuse anything else. With `route.use` and no
`route.open`, an HTTP destination is not reachable any other way; an SSH server and a database are also opened as in §2,
because the credential is used inside that connection.

**HTTP.** The address of the route is the root of the API. Any request to `<route>/<path>` goes on to the destination with
the stored credential in its header, over TLS if the owner said so, and the answer comes back.

- The caller's `Authorization` and `Cookie` MUST NOT reach the destination. Its `Set-Cookie`, `WWW-Authenticate` and CORS
  headers MUST NOT come back.
- The answer comes from the authority's origin, so it MUST carry `Content-Security-Policy: sandbox` and
  `X-Content-Type-Options: nosniff`.
- A `401` of the destination is about the stored credential, not about the caller: it is answered as `502`.

**SSH.** The authority makes the key. The owner puts the public one on the server.

| Request | Answer |
|---|---|
| `GET <route>/key` | `{ "user", "publicKey", "hostKeys" }`. `hostKeys` is empty if the owner did not say them |
| `POST <route>/sign` `{ "data": <base64> }` | `{ "signature": <base64> }`, as an SSH agent returns it |

The authority MUST sign only an SSH user authentication request (RFC 4252 §7) for that user with that key. A program that
is given `hostKeys` MUST NOT accept another.

**PostgreSQL.** `POST <route>/login` creates a user for the caller, a member of the roles the owner chose, that stops
working at `expiresAt`: `{ "user", "password", "database", "expiresAt" }`. The caller then opens the route as in §2. The
stored credential needs `CREATEROLE` and those roles with `ADMIN OPTION`, and SHOULD NOT be a superuser.

A route with no credential of the kind that was asked for answers `404`.

## 5. Being a node

The shape is that of draft-rosomakho-masque-reverse-connect-01. Paths are under the path of the issuer.

1. **Listen.** `GET <issuer path>/.well-known/masque/listen/<limit>/6/` with `Upgrade: connect-listen` and the node's
   token. `<limit>` is what this machine gives (§5.2), percent-encoded.
2. **Learn what it carries.** The authority sends `TORFAX_ROUTES` with the destinations granted through this node, and
   again when they change. A node MUST NOT open a destination it was not told about, or outside its limit.
3. **Accept.** For each `CONNECTION_REQUEST` it connects to the destination and then makes a second request,
   `GET <issuer path>/.well-known/masque/accept/<request id>/` with `Upgrade: connect-accept`. That one carries the bytes,
   as in §2. If it could not connect, it sends the reason and declines.
4. **Stay.** It reports its status every 30 seconds. It connects again when the connection is lost.

The authority MUST NOT keep a node connected with a token issued before its key was replaced.

The capsules of steps 2 and 3 have no assigned codes yet. Their numbers here are provisional and are listed in
`packages/sdk/src/channel.ts`; a new version of the channel, negotiated with `Torfax-Channel`, will change them.

### 5.1 Joining with a code

An authority MAY let a machine ask to be registered, so that nobody carries a key from one place to the other. It is
RFC 8628, for a client the authority does not know yet. Such an authority publishes `device_authorization_endpoint`.

1. **The machine asks,** with its own key and before it has a name:
   - `client_id` is the thumbprint URI of its public key (RFC 9278), and it authenticates with `private_key_jwt` (§1.5 of
     the profile). The assertion carries the public key in its `jwk` header (RFC 7515 §4.1.3).
   - `resource` is `<issuer>/nodes` and `scope` is `route.carry`.
   - `authorization_details` has one object: `type` `urn:torfax:params:oauth:enrollment`, `name`, how it wants to be
     called, and `limit`, what it gives (§5.2).
2. **It shows `user_code`** and asks the token endpoint as RFC 8628 §3.4 says, authenticating the same way.
3. **The owner types the code at the authority.** The authority MUST show the name, the thumbprint of the key and the
   limit in words, and MUST tell her to approve only a machine she is looking at (RFC 8628 §5.4). Approving takes her
   presence (§4 of the profile).
4. **The machine is registered with that key,** and the token response says under which name, in `authorization_details`.
   From then on it is a registered caller like any other, with that name as its `client_id`.

Approving gives no access: the node carries what is granted through it later. Whoever asks is anonymous, so the
authority MUST bound how many requests wait and MUST NOT list them: one is reached only by its code. An approved request
MUST be answered only to the key that made it.

A machine that was installed again asks with the name it had. The authority MUST NOT give it that name unless the owner
says it is the same machine, and MUST NOT offer the name of a caller that did not join with a code. The earlier key
stops being valid, and what is connected with it is cut.

### 5.2 What a node gives

A list separated by commas, of up to 64 items. A destination is given if any item covers it.

| Item | Gives |
|---|---|
| `*` | everything the machine reaches |
| `.` | the machine itself |
| `10.0.3.0/24`, `10.0.3.7`, `printer.example`, `*.shop.example` | those addresses or names, on any port |
| `10.0.3.7:443`, `10.0.3.0/24:443`, `.:22`, `[fd00::7]:443` | the same, on that port only |

The node enforces it, and it is the only thing that limits whoever takes over the authority. The authority SHOULD show it
to the owner, and SHOULD tell her when she grants a destination that the node does not give.

## 6. What is recorded

Who connected, through which node, to where, when, how many bytes each way, and why it was cut. For a stored credential,
who used it and how: an HTTP method and status, a user name. If the caller acts for a person, also who she is. Never the
bytes, the paths or the credential.

## 7. Security

- **The route is a way in, not a password.** With `route.open` the destination keeps asking for whatever it asks.
- **What a stored credential can do is what its account can do** in that system. The authority does not narrow it: the
  owner stores one with the least that is needed.
- **SSH reaches further than its server.** Whoever enters by SSH can connect from there to the rest of that network, unless
  the server forbids it.
- **An authority that keeps credentials is worth more to whoever breaks into it.** They are sealed at rest, and the
  authority can open them.
- **The authority can read what is not encrypted,** and so can the node. Use TLS to the destination when either is run by
  someone you do not trust with the content.
- **Granting a route to a wide destination grants what is behind it.** A grant names one address and one port.
- **Whoever takes over an authority reaches every network that hangs from it,** as far as each node gives (§5.2). No rule
  of the authority stops that; what each node gives does.
- **A local port opened for a program that does not speak connect-tcp** can be used by any program of that machine.

## 8. Where it comes from

| Part | From |
|---|---|
| opening | draft-ietf-httpbis-connect-tcp-18, RFC 9110 §7.8, RFC 9297 |
| being a node | draft-rosomakho-masque-reverse-connect-01, which expired on 2026-12-23 |
| joining with a code | RFC 8628, 9278, 9396 |
| why it did not open | RFC 9209 |
| who may, and for which resource | the profile: RFC 6749, 6750, 8707, 9068, 9728 |
| a person, from a terminal | §7 of the profile, RFC 8252 |
| what is signed for SSH | RFC 4252 §7, draft-miller-ssh-agent |

What this document declares, because no standard names it: the metadata member `nodes_endpoint`, the scopes `route.open`,
`route.use` and `route.carry`, the address of a route and what is asked under it (`/key`, `/sign`, `/login`), the answer of
`GET <issuer>/nodes`, the document at `<issuer>/oauth/terminal`, the detail type
`urn:torfax:params:oauth:enrollment`, the list with ports of §5.2, the `Torfax-*` capsules and header, and the use over
WebSocket.

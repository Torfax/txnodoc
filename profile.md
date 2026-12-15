# The profile — working draft

**Status:** draft 6, 2026-12-06. Not published. The name is undecided.
**Changes from draft 5:** an authority may have several owners, and is recovered from its machine in the open (§4,
§5); a receiver says which claims it recognizes a person by, and an owner opens them per resource (§2.4, §5.4, §7.1,
§7.4); lifetime limits allow for clocks, a grant is spent once also without `jti`, key sets are asked for with their
own media type, and a cluster was tested as the issuer of a grant (§1.5, §2.2, §3).
**License of this text:** CC BY 4.0.

This is a profile of existing standards. It defines no new protocol. It says which standards an authority, a caller and
a receiver use, with which options, so that any of the three can be replaced by software that has never heard of this
project.

A section is written only after its interoperability tests pass against software from outside this project. Each
section ends with its evidence and with what it states that was not tested. Sections that are planned are listed at
the end, with no normative text.

Every MUST that can be observed from outside is a check of the suite in `suite/`, which is given URLs, a caller's
identifier and its key, and nothing of the reference implementation (§6).

Where this profile departs from a standard, or declares a convention no standard defines, it says so in the section,
and the appendix lists them all.

The key words MUST, MUST NOT, SHOULD and MAY are to be read as in RFC 2119 and RFC 8174.

## Roles

- **Authority.** An OAuth 2.0 authorization server run by whoever owns the services it speaks for: a person, a small
  organization. It issues access tokens.
- **Caller.** A service that asks the authority for a token and presents it.
- **Receiver.** A service, or any verifier, that accepts tokens from the authorities its owner approved.
- **Owner.** Whoever the authority answers to. Section 4 says how a person is one.
- **Person.** Anyone the authority's people provider authenticates, when it names one. Section 7 says how the
  authority acts for her.

A **grant** is the authority's record that a caller may obtain tokens for one resource, with a list of scopes. How an
owner registers a caller with its public key, makes a grant, or answers a request is the authority's own interface.
This profile does not define it: it defines what travels between authorities, callers and receivers. Two kinds of
grant are made to callers nobody registered: to all of them, and to one of them by the URL of its document (§7.2).

Two rules hold everywhere:

- **Errors.** Every error this profile names is an OAuth error response (RFC 6749 §5.2), with status 400 unless the
  section gives another.
- **Clocks.** Wherever two times are compared, an implementation MAY allow for a difference of up to 30 seconds
  between its clock and the other party's. One that does allows for it also in the limits on how far ahead a JWT it
  receives may expire —an assertion (§1.5), a grant (§3.3)—: a JWT at the limit, signed by a clock a few seconds
  ahead, is accepted.

## 1. The authority as issuer

Two things are asked here, of two kinds of issuer.

- **Any issuer** that a receiver of this profile can approve meets sections 1.1 to 1.4. In short: it issues RFC 9068
  access tokens and publishes its keys. It does not need to know this profile exists. Not every authorization server
  can be configured to do it: some issue access tokens with another `typ` or with other claim names, and a receiver of
  this profile rejects those (§2.3).
- **An authority of this profile** meets all of section 1. Where 1.1 to 1.4 ask more of it than a receiver needs, the
  sentence begins "An authority of this profile". Sections 1.5 and 1.6 are entirely about it: they describe its token
  endpoint. An issuer from outside the profile may authenticate callers and pick the audience of a token in its own
  way; a receiver cannot tell, and does not need to.

### 1.1 Issuer identifier

- The issuer identifier MUST be an `https` URL with no query and no fragment (RFC 8414 §2). It MAY have a path.
- The `iss` claim of every token MUST be exactly that identifier.
- An authority of this profile uses an identifier with no trailing slash.

An authority reachable only over plain HTTP, or whose issuer is not a URL, is outside this profile.

### 1.2 Metadata

- An issuer MUST publish its metadata at the RFC 8414 §3 location, at the OpenID Connect Discovery 1.0 §4 location, or
  at both. For an issuer with a path, RFC 8414 puts the well-known segment between the host and the path (§3.1), and
  OpenID Connect Discovery puts it after the path.
- The metadata MUST contain `issuer` and `jwks_uri`.
- The `issuer` in the metadata MUST equal the identifier the metadata was fetched for (RFC 8414 §3.3).

An authority of this profile publishes it at the RFC 8414 location, and there the metadata MUST also contain
`token_endpoint`, `grant_types_supported`, `token_endpoint_auth_methods_supported`,
`token_endpoint_auth_signing_alg_values_supported` and `response_types_supported`.

- An authority with no people provider (§7.1) has no authorization endpoint. It MUST NOT publish
  `authorization_endpoint`, and `response_types_supported` is an empty array: RFC 8414 §2 requires the member.
- An authority with a people provider publishes `authorization_endpoint` and the members of §7.8.
- An authority that issues refresh tokens (§5.3, §7.6) publishes `revocation_endpoint` (RFC 7009).

**Discovery by verifiers.** An authority of this profile MUST also publish the same document at
`<issuer>/.well-known/openid-configuration`, with these members added or replaced:

| Member | Value |
|---|---|
| `id_token_signing_alg_values_supported` | the algorithms of §1.4 |
| `subject_types_supported` | `["public"]` |
| `response_types_supported` | `["id_token"]` |

This is a declared convention, not something a standard requires. The authority is not an OpenID Provider: it issues
no ID Tokens. Verifiers that are given only an issuer URL look for its keys in that document, and issuers of workload
tokens already publish it for that reason. `authorization_endpoint` is omitted, also when the authority has one (§7):
an OpenID Relying Party that found it there would ask for an ID Token. The members of §7.8 that describe it are
omitted with it. `response_types_supported` says `["id_token"]` there because OpenID Connect Discovery requires a value
and that is the one those issuers publish. It is not a capability: nothing can be requested with it.

### 1.3 Keys

- `jwks_uri` MUST return a JWK Set (RFC 7517 §5) with public keys only.
- Each key an issuer signs tokens with MUST carry `kid`, and the token names it in its header. The set may also hold
  keys for other uses, such as encryption; a receiver ignores them.
- After a signing key is replaced, the issuer MUST keep publishing it for at least the longest lifetime of a token it
  signed, unless the key was compromised. A receiver needs no action when keys rotate.

An authority of this profile also sets `alg` and `use: "sig"` in each signing key. It SHOULD publish a new key for 300
seconds before it signs with it: verifiers cache an issuer's keys, and some wait before fetching again for a `kid`
they do not know. When a key is compromised the authority signs with a new one at once and stops publishing the
compromised one: every token signed with it stops verifying, which is the purpose.

### 1.4 Access tokens

- Access tokens MUST follow RFC 9068: the header `typ` is `at+jwt`, and the claims `iss`, `sub`, `aud`, `exp`, `iat`,
  `jti` and `client_id` are present.
- They MUST be signed with an asymmetric algorithm. An authority of this profile signs with ES256 (RFC 7518 §3.4).
  **This departs from RFC 9068 §2.1**, which requires authorization servers to support RS256. ES256 is among the
  algorithms FAPI 2.0 allows; RS256 is not.
- `aud` MUST name the resource the token is for (RFC 8707). An authority of this profile puts a single string there.
- When a caller acts for itself, an authority of this profile sets `sub` to the caller's `client_id` (RFC 9068 §2.2).
- `client_id` identifies the caller. Receivers identify a caller by `iss` and `client_id`; `sub` is not comparable
  across issuers (RFC 9068 §2.2 only recommends that it match the client when no person is involved).
- `scope`, when present, is the space-separated list of what was granted (RFC 6749 §3.3).
- A token of an authority of this profile MUST NOT live longer than 3600 seconds. The default SHOULD be 300 seconds or
  less.

**Withdrawal is not immediate.** A receiver verifies a token without asking the authority, so a token already issued
stays valid until it expires. Withdrawing a caller or a grant stops new tokens. Deployments choose the lifetime with
that in mind.

### 1.5 Caller authentication

- A caller authenticates at the token endpoint with `private_key_jwt` (RFC 7523 §2.2). Its key is its own: it holds no
  secret it shares with the authority. The only exception is a caller that cannot sign, to which the authority gave an
  API key (§8).
- A caller is either registered at the authority, which holds its public keys, or, when the authority has a people
  provider, identified by its client ID metadata document (§7.2), which publishes them. A caller whose document
  declares no key authenticates with `none`: it sends its `client_id` and nothing else, and only for the grants and
  the endpoint of §7.5 and §7.6. It is refused everywhere else, as an unknown caller.
- In the assertion, `iss` and `sub` MUST both be the caller's `client_id`. A `client_id` contains no `#` and no
  whitespace (§3.4 relies on it); the URL of a client ID metadata document has no fragment, so neither does it. When
  the request also carries `client_id`, it MUST be the same (RFC 7523 §3).
- `aud` MUST be the authority's issuer identifier and nothing else (RFC 10070): that string, or an array with that one
  element. The authority MUST reject an assertion with any other audience, or with more than one. The token endpoint
  URL is not an accepted audience.
- The assertion MUST carry `exp` and `jti`. The authority MUST reject an assertion that expires more than 300 seconds
  ahead, measured with the allowance for clocks (under Roles), and MUST reject a `jti` it has already seen from that
  caller. It remembers a `jti` until the assertion that carried it expires. `iat` is optional (RFC 7523 §3): when the
  assertion carries it, the authority MUST reject one issued more than 300 seconds ago or in the future, with the
  same allowance.
- The caller SHOULD set the header `typ` to `client-authentication+jwt`. The authority accepts an assertion with that
  `typ` or with none, and MUST reject one with any other value.
- The assertion MUST be signed with ES256, with a key the authority holds the public half of: the caller's registered
  key, or one its document publishes. The authority never sees the private key.
- The authority's metadata lists `private_key_jwt` in `token_endpoint_auth_methods_supported`, `none` when it has a
  people provider, and `client_secret_basic` and `client_secret_post` while it has a caller with API keys (§8.2). An
  authority that is also an OpenID Provider may list other methods for the applications that sign people in; those are
  outside this profile. It MUST NOT accept a shared secret in place of the key of a caller that registered one, and MUST
  refuse a request that carries one, in the body or in the `Authorization` header, also from a caller that authenticates
  with `none` (CIMD §5). A secret is accepted only from a caller of §8, and only an API key the authority gave it.

### 1.6 Token request

- The grant is `client_credentials` (RFC 6749 §4.4), sent as `application/x-www-form-urlencoded`.
- The request MUST carry exactly one `resource` (RFC 8707): an absolute URI with no fragment. It becomes the `aud` of
  the token.
- `scope` MAY narrow the request. Without it, the token carries everything the caller was granted for that resource.
- The authority MUST NOT sign what was not granted. Errors use the OAuth codes:

| Case | `error` | Status |
|---|---|---|
| Unknown or withdrawn caller; bad or reused assertion; no caller authentication; a shared secret in the request body from a caller that is not of §8 | `invalid_client` | 400 |
| A shared secret, or anything else, in the `Authorization` header | `invalid_client` | 401 |
| No grant for that resource; `resource` missing, repeated or malformed | `invalid_target` | 400 |
| A scope that was not granted | `invalid_scope` | 400 |
| A grant type the authority does not support | `unsupported_grant_type` | 400 |

- The 401 carries a `WWW-Authenticate` challenge for the scheme the caller used (RFC 6749 §5.2). In every other case
  `invalid_client` is a 400: a 401 needs a challenge (RFC 9110 §15.5.2), and no HTTP authentication scheme carries a
  caller's assertion.
- When more than one case applies, the authority answers the first of: `unsupported_grant_type`, `invalid_client`,
  `invalid_target`, `invalid_scope`.
- A successful response has `access_token`, `token_type` (`Bearer`), `expires_in` and `scope`, and MUST be sent with
  `Cache-Control: no-store` (RFC 6749 §5.1).
- An `error_description`, when there is one, is for the developer of the caller: it uses only the characters RFC 6749
  §5.2 allows, printable ASCII with no `"` and no `\`. The same holds for every `error_description` in a
  `WWW-Authenticate` challenge (RFC 6750 §3).

### 1.7 Evidence

Tested on 2026-11-27 with the reference implementation as the authority. Key rotation was tested switching at once,
which is the harder case for a verifier.

| Other party | What it did | Test |
|---|---|---|
| A caller written with a crypto library and HTTP, no SDK | obtained tokens; was refused in each case of §1.6 | `interop/lib.mjs` |
| HashiCorp Vault 2.2.2, JWT auth | verified tokens by `jwks_url` and by issuer discovery; refused a tampered, an expired, a wrong-audience and a wrong-subject token; kept working after key rotation | `interop/vault.mjs` |
| Kubernetes v1.34.1 API server | given only the issuer URL, authenticated the caller; refused a tampered, an expired and a wrong-audience token; kept working after key rotation | `interop/kubernetes.mjs` |

The suite (§6) repeats from outside every refusal of §1.5 and §1.6 and the three ways of replacing a key. It found two
faults in the reference implementation, since fixed: it accepted a caller's assertion with a second audience, and it
answered 401 with no challenge.

Not tested: a verifier in a public cloud, which needs an issuer reachable from the internet with a publicly trusted
certificate.

## 2. The receiver

### 2.1 Approved issuers

- A receiver is configured with the resource it is (RFC 8707) and the list of issuers its owner approved. Approving an
  issuer is naming its identifier and, when its TLS certificate is not publicly trusted, its CA. A CA named for an
  issuer is the only one trusted for that issuer.
- `iss` is compared with the approved identifiers as an exact string.
- A receiver MUST reject a token whose `iss` is not in that list, and MUST NOT fetch anything from that issuer to
  decide. A token does not make a receiver call a server its owner never named.
- A receiver MUST treat every approved issuer the same way. It does not know, and does not ask, what software runs it.
- A receiver that serves several owners MUST bind each approved issuer to the owner who named it. What a token of that
  issuer opens is that owner's and nothing more, and no claim of the token widens it.

### 2.2 Finding an issuer's keys

- The receiver fetches the issuer's metadata from the RFC 8414 location. If that gives no usable document —any status
  other than 200, or a body that is not this issuer's metadata— it tries the OpenID Connect Discovery location (§1.2).
  It MUST reject metadata whose `issuer` is not the approved identifier.
- It MUST NOT follow redirects when it fetches an issuer's metadata or keys: a redirect leads to a server nobody
  named.
- It takes the keys from `jwks_uri`, asking for `application/jwk-set+json` (RFC 7517 §8.5.1) as well as
  `application/json`: some issuers serve a key set only with its own media type, and answer 406 to a request for the
  other. It MAY cache them. It SHOULD NOT use keys it fetched more than 3600 seconds ago without fetching them again:
  a key the issuer withdrew has to stop being trusted.
- On a token signed with a `kid` it does not know, a receiver SHOULD fetch the keys again (OpenID Connect Core
  §10.1.1). It SHOULD limit how often, per issuer, so that an invented `kid` cannot be used to make it call the issuer
  without end: once every 10 seconds is enough. If the key is still not there, or the receiver is not fetching yet,
  the token is not valid.
- A receiver MAY reject a token whose header names no `kid` (§1.3 asks issuers for it).

### 2.3 Validating a token

- The receiver validates as RFC 9068 §4 says: `typ` is `at+jwt` or `application/at+jwt`; the signature verifies with
  a key of that issuer; `iss` is that issuer; the token has not expired; `aud` names this resource. `aud` names it
  when it is that exact string, or an array that contains it.
- A token with any other `typ` MUST be rejected (RFC 9068 §4), also when everything else is in order.
- This profile adds that `sub`, `iat`, `jti` and `client_id` MUST be present. RFC 9068 §2.2 asks them of issuers; a
  receiver of this profile checks them.
- A receiver MUST accept ES256 and RS256; RFC 9068 §2.1 requires RS256 of resource servers. It MAY accept other
  asymmetric algorithms. It MUST NOT accept `none` or a symmetric algorithm.
- What the request needs is compared with `scope`. A token with no `scope` carries none.
- A token carrying `cnf.jkt` is bound to a key (RFC 9449). The receiver MUST require a valid DPoP proof for the request
  (RFC 9449 §4.3) and MUST NOT accept that token as a plain bearer token. A token bound in a way the receiver does not check —any
  other member of `cnf`— MUST be rejected.
- `jti` is not used to detect replay. A bearer token can be presented again until it expires; that is what its short
  lifetime and, later, key binding are for.

### 2.4 Answering

| Case | Status | `WWW-Authenticate` |
|---|---|---|
| No token | 401 | `Bearer resource_metadata="..."`, with no `error` (RFC 6750 §3.1) |
| A token that is not valid, or from an issuer that is not approved | 401 | with `error="invalid_token"` |
| A valid token that does not carry what the request needs | 403 | with `error="insufficient_scope"` and the `scope` needed |
| The receiver needs the issuer's metadata or keys to decide and cannot obtain them | 503 | no decision was made about the token |

The 503 is for a receiver that could not decide: the issuer does not answer, or answers something that is not its
metadata or its keys, and what the receiver has cached is not enough. Whether a token that is invalid on its face
(expired, another audience) gets a 401 before the receiver looks for keys is the receiver's choice.

- The receiver MUST publish its metadata as RFC 9728 §3 says, with `resource` and, in `authorization_servers`, the
  issuers it accepts. The challenge for a missing token points to it (`resource_metadata`, RFC 9728 §5.1); the other
  challenges SHOULD too.
- A receiver that accepts tokens issued for a person (§5, §7) SHOULD list in `scopes_supported` the scopes a caller
  asks for to act for a person. RFC 9728 §2 makes the member RECOMMENDED and lets it be partial, and §7.2 says it is not
  a list to ask for whole; here it has one meaning: what may be asked for on behalf of a person. A receiver may accept
  other scopes, granted to services (§1.6), and leaves them out of the list. It is what a caller reads to know what
  to ask for, and one that read a service's scope there would ask a person for something that is not hers to give.
- A receiver that knows people by something other than their provider's issuer and `sub` —their e-mail address, an
  employee number— SHOULD say so in its metadata with `identity_claims_supported`: the names of the ID Token claims it
  can recognize a person by, any one of them enough. This profile declares the member (appendix); RFC 9728 §2 allows
  additional ones. When present, it MUST be a non-empty array of claim names, none of them one that an owner cannot
  open (§7.1). It asks for nothing: what travels is what an owner of the authority opens for that resource (§7.1). A
  receiver that publishes nothing recognizes people by `sub_id` (§5.7).
- A receiver MUST NOT recognize a person by `email` or `phone_number` unless the token says `email_verified` or
  `phone_number_verified` is `true`. It recognizes her by an identity claim only in a token for a person (§5.7) that
  it accepted (§2.3). Once it has recognized her, it SHOULD keep her provider's issuer and `sub`, from `sub_id`, and
  recognize her by those from then on: an address can pass to another person, a `sub` cannot (OpenID Connect Core
  §5.7). What she may do is still the receiver's decision (§5.7).

**What each operation needs is said by the receiver's own description, in its own standard.** This profile defines
no description and does not redefine one; it asks that the description a receiver already publishes say how to
authorize, as its standard does:

- an OpenAPI 3.1 description SHOULD have a `securityScheme` of type `oauth2` (with the authorization code flow) or
  `openIdConnect` that points to an authority the receiver accepts, and `security` in each operation with the scopes
  it needs;
- an MCP server says it in its challenge: `insufficient_scope` with the `scope` needed (RFC 6750 §3), as in the table
  above, and in the annotations of its tools (`readOnlyHint`, `destructiveHint`).

A receiver MAY list its descriptions in an API catalog (RFC 9727, `/.well-known/api-catalog`, a linkset with a
`service-desc` link to each). It is how a caller that knows only a domain finds them; this profile adds nothing to it.
- What a receiver answers when the token is valid and its `authorization_details` do not allow the request is its
  own: the types are its own (§5.6).

### 2.5 Evidence

Tested on 2026-11-27 with the reference implementation as the receiver. It validates tokens with a certified OAuth
library and adds only the list of approved issuers and the answers of §2.4.

| Other party | What happened | Test |
|---|---|---|
| Keycloak 26.8.2 as an approved issuer, next to an authority of this profile | with one configuration, the receiver accepted tokens from both; it kept accepting after each of them rotated its key | `interop/keycloak.mjs` |
| Keycloak, a client with two settings changed (RFC 9068 header type, ES256) | emits the token of §1.4 | same |
| Keycloak, a client as created by default | emits `typ: JWT` signed with RS256; rejected for the `typ` alone | same |
| Keycloak, asked for a `resource` | ignored it and used the audience from its configuration: it meets §1.1 to §1.4, not §1.6 | same |
| An authority nobody approved | its token was rejected and it was never contacted | same |
| Keycloak 26.8.2 signing with RS256, its default | the receiver passed the suite's checks for this section with those tokens, also after Keycloak replaced its key | `interop/suite.mjs` |
| A receiver written in Python from this document alone | passed the suite's checks for this section on its first run. On 2026-12-06, with the run waiting for a token to expire: 21 of 21, and 2 that cannot be tested from outside | `interop/receptor-python.mjs` |

The Python receiver was written on 2026-11-28 by an AI agent that was given this document and nothing else from the
repository. It is a second implementation, not an independent one: a person from outside has not done the same yet.
Where it had to guess is listed in `interop/receptor-python/README.md`; what changed an observable result is now said
in this section.

Two receivers were written without the reference implementation, each with a standard JOSE library of its language:
«Mi ERP», in Node with `jose` (`torfax-dev/labs/organizacion`), and an ERP in Python, for a real organization. Both
publish what this section asks —RFC 9728 with `scopes_supported`, an OpenAPI description with an `oauth2` scheme that
points to their authority and `security` per operation— and a caller discovered both from that and nothing else. The
caller was Torfax Platform, which is not software from outside this project: what it shows is that the description is
enough, not that another caller reads it the same way. The suite checks `scopes_supported` and, when there is an API
catalog, the description, as warnings (§6).

What §2.4 says of identity claims was tested with the receiver of §7.9, written without the reference implementation.

Not tested: an issuer that sends key-bound tokens; a token bound in another way; the 503; a receiver that serves
several owners (§2.1).

## 3. Between owners

A caller of one owner reaches a receiver of another. Each owner runs its own authority, they have no prior
relationship, and there is no registry that introduces them. The mechanism is OAuth Identity and Authorization
Chaining Across Domains (`draft-ietf-oauth-identity-chaining`): the caller's authority vouches for it with a JWT
authorization grant, and the receiver's authority issues the access token, deciding with its own grants.

The receiver's list of approved issuers (§2.1) does not change: it does not approve the caller's authority. A receiver
that did would let another owner decide who enters and with what.

### 3.1 The acts of the two owners

- **The caller's owner** grants its caller the other authority as an audience, naming the most the caller may ask for
  there.
- **The receiver's owner** approves the other authority, by its issuer identifier and, when its certificate is not
  publicly trusted, its CA. Before approving, the authority MUST fetch the other authority's metadata and keys, found
  as §2.2 says, and show what is being approved. An issuer that is not an authority of this profile —one that signs
  the tokens of the workloads it runs, such as a cluster or a continuous-integration service— is approved the same
  way, and has to let its metadata and keys be read without credentials.
- **The receiver's owner** grants a named caller of that authority access to a resource. Approving an authority grants
  nothing by itself.

### 3.2 Obtaining the authorization grant

At its own authority, the caller:

1. Requests an access token for the authority itself: a `client_credentials` request (§1.6) with `resource` set to the
   authority's own issuer identifier. The authority issues it to any caller, with no scope.
2. Exchanges it (RFC 8693 §2.1), authenticating as in §1.5:

| Parameter | Value |
|---|---|
| `grant_type` | `urn:ietf:params:oauth:grant-type:token-exchange` |
| `subject_token` | the access token of step 1 |
| `subject_token_type` | `urn:ietf:params:oauth:token-type:access_token` |
| `resource` or `audience` | the issuer identifier of the other authority; exactly one target |
| `requested_token_type` | optional; if present, `urn:ietf:params:oauth:token-type:jwt` |
| `scope` | optional; narrows what the grant lets the caller ask for |

- The authority MUST reject a `subject_token` it did not issue to the caller that is authenticating, with
  `invalid_request` (RFC 8693 §2.2.2). The Identity Chaining draft recommends this check (§5.3); this profile requires
  it. Any access token the authority issued to that caller is accepted; the one of step 1 is the one to use.
- It MUST refuse with `invalid_target` when the caller was not granted that authority, and when the request names more
  than one target. A `requested_token_type` other than the two this profile uses (here and in §5.5) is refused with
  `invalid_request`.
- The response carries the grant in `access_token`, with `issued_token_type` `urn:ietf:params:oauth:token-type:jwt` and
  `token_type` `N_A` (RFC 8693 §2.2.1).

The grant is a JWT signed like the authority's tokens, with `iss`, `sub` (the caller's `client_id`), `aud` (the other
authority's issuer identifier, a single value), `iat`, `exp`, `jti` and, in `scope`, what the caller may ask for. Its
`typ` is `JWT`, not `at+jwt`. It MUST NOT live longer than 300 seconds; the default is 60.

### 3.3 Presenting the grant

At the other authority's token endpoint (RFC 7523 §2.1):

| Parameter | Value |
|---|---|
| `grant_type` | `urn:ietf:params:oauth:grant-type:jwt-bearer` |
| `assertion` | the grant |
| `resource` | the resource the token is for; exactly one |
| `scope` | optional |

The authority validates the grant as RFC 7523 §3 says, and:

- MUST reject a grant whose `iss` is not an approved authority, or whose signature does not verify with a key that
  authority publishes. On an unknown `kid` it fetches the keys again, at a limited rate.
- MUST reject a grant whose `aud` is not its own issuer identifier. The token endpoint URL is not accepted.
- MUST reject a grant that expires more than 600 seconds ahead, measured with the allowance for clocks (under Roles).
  The limit is wider than the 300 seconds of §3.2 to admit grants of issuers that are not of this profile: the
  shortest token some workload platforms issue lives exactly 600 seconds (§3.6). `iat` is optional, as in §1.5: when
  the grant carries it, the authority MUST reject one issued more than 600 seconds ago or in the future, with the same
  allowance.
- MUST accept a grant only once. A grant with `jti` is spent by its `jti`, per approved authority; one without, by a
  digest of the whole grant. Either is remembered until the grant expires. `jti` is not required: some issuers do not
  set it. A grant is spent once it has been verified, also when the request is then refused.
- MUST reject the request when the subject has no grant here at all (Identity Chaining §2.4.2).
- MUST NOT put in the token more than its own owner granted. A `scope` in the grant narrows that; it never adds. A
  grant with no `scope` narrows nothing.
- MUST NOT issue a refresh token. The Identity Chaining draft recommends against it (§5.4); this profile forbids it.

Client authentication is not required: the caller is not a client of this authority. If client credentials are sent,
they MUST be validated (RFC 7523 §3.1).

**What counts as a grant.** Any JWT that meets the above. The authority does not look at its `typ`, so that an
authorization server with no token exchange can vouch for its caller with an access token whose audience is this
authority (§3.6). A grant is a bearer credential: for its short life, whoever holds it can obtain what its subject was
granted here. It travels only over TLS, and only to this authority's token endpoint.

| Case | `error` |
|---|---|
| Not an approved authority; bad signature; wrong audience; expired; reused; a subject with no grant here at all | `invalid_grant` |
| The subject has no grant for that resource; `resource` missing | `invalid_target` |
| A scope it was not granted, or that its own authority did not let it ask for | `invalid_scope` |
| Client credentials were sent and are not valid | `invalid_client` |

An authority MUST NOT fetch anything from an authority that is not approved in order to decide about its grant.

### 3.4 The token

The access token is the one of §1.4, issued by the receiver's authority. The draft leaves undefined how identity is
carried across domains. This profile declares a convention:

- `client_id` and `sub` are `<issuer of the caller's authority>#<sub of the grant>`. A receiver identifies callers by
  `iss` and `client_id`, so a caller from another authority cannot be mistaken for a local one with the same name.
- `sub_id` carries the same in parts, in the `iss_sub` format of RFC 9493 §3.2.3. A receiver that needs the parts
  reads them there, and does not split the string.
- No caller registered at the receiver's authority can have such a name, because a `client_id` contains no `#` (§1.5).
- Here `sub_id` names a caller, not a person. The token has no `act`, and that is how a receiver tells (§5.7), also
  when the caller's authority happens to be the identity provider of this authority's owner.

### 3.5 Metadata

- An authority that issues grants lists the token-exchange grant type in `grant_types_supported` and publishes
  `identity_chaining_requested_token_types_supported` (Identity Chaining §3).
- An authority that accepts them lists `urn:ietf:params:oauth:grant-type:jwt-bearer`.
- A caller learns which authorities a receiver accepts from the receiver's metadata (`authorization_servers`, RFC
  9728). When there are several, it asks one that approved its own authority; this profile does not define how it
  learns which.

### 3.6 Evidence

Tested on 2026-11-27. The caller is written with a crypto library and HTTP, with no SDK. Test:
`interop/entre-duenos.mjs`; the last row, on 2026-12-04, `interop/identidad-del-lugar.mjs`.

| Caller's issuer | Receiver's authority | What happened |
|---|---|---|
| reference implementation | reference implementation | with the three acts the receiver accepted the caller; without any one of them there was no token; a token the caller's authority issued on its own for the receiver was rejected, as a token and as a grant |
| Keycloak 26.8.2 | reference implementation | a Keycloak access token whose audience is the receiver's authority was accepted as the grant. Keycloak names its client by a service-account identifier, which is what gets granted. Its `scope` carried its own names, so there was no token until its administrator named the permission as the receiver's owner names it |
| reference implementation | Keycloak 26.8.2 | Keycloak accepted the grant and issued its token. It also required the caller to be one of its clients and authenticate, and the subject to be one of its users linked to the other authority. Its token lacked `client_id` until a client setting added it |
| a Kubernetes cluster (k3s v1.34.1), signing its service account tokens | reference implementation | approved by its issuer URL and CA once the cluster let its OpenID discovery and keys be read without credentials: by default it answers 403, and its key set answers 406 to `application/json`. A service account was granted by its `sub`, `system:serviceaccount:<namespace>:<name>`. A token requested for the authority's audience with the shortest life the cluster gives, 600 seconds, was accepted, also bound to a pod; it carries `jti` and no `typ`. Presented twice, refused. Refused as well: another service account with no grant, another resource, another audience, the cluster's default audience, a token of 3600 seconds (a projected volume that does not say `expirationSeconds`), a token bound to a pod with 3607 seconds, and an expired one. The token a pod mounts by default has the API server's audience and, with the default extension, lives a year. 23 of 23 |

In the third row, when the caller's authority published its new key before signing with it (§1.3), Keycloak noticed
nothing. When it switched at once, Keycloak rejected the first grant signed with the new key and accepted the next one
some seconds later.

Not tested: an authority other than the reference implementation issuing the grant through token exchange; a
continuous-integration service as the issuer.

## 4. The owner

### 4.1 An authority has no accounts

- An authority MAY have one or more owners: people identified by one OpenID Provider the owners chose, all of them by
  the same one. The authority keeps the provider's issuer identifier, the client it is registered as there, and each
  owner's `sub`. It keeps no password and no key of an owner.
- The first owner is whoever signs in when ownership is established. Adding another takes two sign-ins: an owner
  approves the act (§4.2), and then the new owner signs in, within a time the authority sets. She is known by the
  `sub` the provider gives, never named beforehand.
- Any owner approves an act, and the authority records which one. No act requires more than one owner. What is asked
  on behalf of one owner is the exception: only she approves it (§5.2).
- Any owner may remove an owner, herself included. The last owner is not removed that way: leaving the authority with
  no owner is an act of its own, with presence too.
- An authority with no owner is administered by whoever controls the machine it runs on, and MUST say so.
- **Recovering from the machine.** When no owner can sign in, whoever controls the machine MAY leave the authority with
  no owner. It is not a new way in: that person could already write the authority's storage (§9.1). The authority
  MUST make it an act of its own, confirmed by whoever runs it, MUST record it with the time and the operating-system
  user that ran it, and MUST show it from then on to whoever administers the authority. What was approved on behalf
  of the owners (§5) is withdrawn; what callers were granted stays.

### 4.2 What requires presence

When the authority has owners, every act that changes who may obtain what requires the presence of one of them:
registering or withdrawing a caller, granting, approving or withdrawing another authority (§3.1), opening or closing
identity claims (§7.1), and adding or removing an owner. A flag or an answer typed in a terminal MUST NOT replace it.
Recovering from the machine (§4.1) is not such an act: it ends the ownership instead of acting under it.

### 4.3 Asking for presence

The authority is a public client of the provider and uses the authorization code flow with PKCE (`S256`). On the
machine of whoever runs the act, the redirect goes to the loopback interface (RFC 8252 §7.3).

| Parameter | Value |
|---|---|
| `scope` | `openid profile email`, and also `phone` when the act approves access to a resource for which `phone_number` is open (§7.1; OpenID Connect Core §5.4). Only `sub` decides who signed in; the rest of what the provider says is used only as §5.1, §7.1 and §9.7 say. The client registered at the provider has to be allowed all of them |
| `max_age` | `0`. The provider re-authenticates the person even if she has a session (OpenID Connect Core §3.1.2.1) |
| `prompt` | `login`, for providers that honour only one of the two |
| `nonce` | a digest of what was shown to the person, followed by a value generated for this request |
| `acr_values` | optional: the authentication class the owner requires of herself |

The idea is the one of RFC 9470, which lets a resource server ask for a recent authentication. Here the authority asks
it of its owners' provider, with a maximum age of zero, and binds the answer to one act.

The digest is SHA-256, base64url, over the authority's own serialization of what it showed. Nobody else computes it.
It stops what came back for one act from being used for another; it does not prove to a third party what the person
saw (§4.5).

### 4.4 Validating

The authority validates the ID Token as OpenID Connect Core §3.1.3.7 says, including its signature, and:

- MUST reject it when `nonce` is not the one of this request;
- MUST reject it when `auth_time` is missing or earlier than the moment the request was made;
- MUST reject it when `iss` and `sub` are not those of an owner or, for what is asked on behalf of one owner (§5.2),
  hers;
- MUST reject it when a class was required and `acr` is another.

It records who approved, through which provider, when, with which `acr` and `amr`, and the digest of the act.

### 4.5 Evidence, and what this does not cover

Tested with the reference implementation, driven from a terminal: one owner on 2026-11-28, `interop/persona.mjs`;
several owners on 2026-12-04, `interop/varias-duenas.mjs`, 29 of 29.

| Provider | What happened |
|---|---|
| Keycloak 26.8.2 | the person signed in and became the owner. After that the same command with a "yes" flag did nothing; neither did a guessed password, nor the cookies of the session the owner had left open: Keycloak asked for the password again. With the owner signing in, the act was done; with another person Keycloak knows, it was not. What came back for one act did not work for another |
| Keycloak 26.8.2, two owners and a third person | adding the second owner took the first one's approval and then the new owner's sign-in; nobody was added when no one signed in in time, or when someone signed in after the time. Either owner approved an act, and the record named which. The third person approved nothing and added no one. What a caller asked on behalf of one owner, named by her `sub` or her address, the other could not approve. Removing an owner withdrew what she had approved on her own behalf and left the other's; the last owner could not be removed that way. Recovering from the machine was refused with a "yes" flag; with the authority's domain typed, it left the authority with no owner, withdrew what had been approved on the owners' behalf, kept the callers' grants, and showed in the status and in the record with the date and the operating-system user. With "only its owners" (§7.1), either owner consented and nobody else |

Two limits are known and are not solved by this section:

- **Presence protects the act, not the storage.** A program running as the owner's operating-system user can write the
  authority's storage directly. The test does it, and the grant stands. An authority has to run where such a program
  cannot write, and receive its acts with the proof of presence.
- **The person who signs in does not see the act** unless she is the one running it: the provider's page only asks her
  to sign in. Showing the act where she can trust it needs the authority's own page, or the provider (RFC 9396, CIBA).
  §7.4 is that page, for a person's consent; the owners' acts still show in the terminal.

Not tested: a required `acr`; a provider other than Keycloak.

## 5. Acting for an owner

A caller, such as a person's AI agent, acts for an owner of the authority with what she approved and nothing more. The
receiver learns both things: on whose behalf the request is made, and who is acting.

### 5.1 Asking

The caller asks at the authority's backchannel authentication endpoint (OpenID CIBA Core 1.0 §7), authenticating as
in §1.5.

| Parameter | Value |
|---|---|
| `login_hint` | REQUIRED. An opaque string that identifies one of the owners. Which values do is the authority's choice, as CIBA leaves it; her `sub` at her provider and her e-mail address there are the usual ones. `login_hint_token` and `id_token_hint` are not used |
| `resource` | REQUIRED. The resource the token is for (RFC 8707); exactly one |
| `scope` | REQUIRED. What is asked for. It MUST NOT contain `openid` |
| `authorization_details` | OPTIONAL. RFC 9396 |
| `binding_message` | OPTIONAL. One line the owner will read; at most 200 characters |
| `requested_expiry` | OPTIONAL. How long to wait for the answer, in seconds |

**The authority is not an OpenID Provider.** CIBA requires the `openid` scope and leaves the behaviour without it
undefined, "such as an OAuth authorization flow" (§7.1). This profile defines that case: the request asks for access,
no ID Token is issued, and a request carrying `openid` is refused with `invalid_scope`.

The authority answers with `auth_req_id`, `expires_in` and `interval` (CIBA §7.3). It delivers results in poll mode
only, and publishes `backchannel_authentication_endpoint` and `backchannel_token_delivery_modes_supported: ["poll"]`.

| Case | `error` |
|---|---|
| No caller authentication, or one that is not valid | `invalid_client`, with status 401 (CIBA §13) |
| No hint, or more than one | `invalid_request` |
| A hint that is not an owner, or that matches more than one; or the authority has no owner | `unknown_user_id` |
| `scope` missing, malformed or containing `openid` | `invalid_scope` |
| `resource` missing, more than one, or one the authority serves itself | `invalid_target` |
| `authorization_details` that is not an array of objects with a `type` | `invalid_authorization_details` |
| A `binding_message` that is too long or has control characters | `invalid_binding_message` |

A resource the authority serves itself is its own issuer identifier, or any resource whose tokens the authority is the
receiver of.

### 5.2 Approving

- The owner reads the request as the authority stored it, not as the caller describes it. What the caller wrote
  (`binding_message`) is shown as written by the caller.
- Approving requires the presence of the owner the request names (§4.4); another owner cannot approve it. Denying
  does not require presence.
- When identity claims are open for the resource (§7.1), the act she reads names them, and they are taken from the
  ID Token of the sign-in with which she approves. One that is missing or not verified there does not travel.
- When an owner stops being one —removed, all owners removed at once, or the authority recovered from the machine
  (§4.1)— what was approved on her behalf is withdrawn. What she consented to as a person of the organization (§7)
  stays.
- The owner chooses until when the approval is valid. It MUST NOT exceed 90 days; the default is 7.
- The owner MAY approve fewer scopes than were asked for, never more.
- The identifier the owner uses to answer is not the `auth_req_id`.
- How the owner learns that a request is waiting, and where she answers, is the authority's own interface.

### 5.3 The result

The caller polls the token endpoint with `grant_type=urn:openid:params:grant-type:ciba` and `auth_req_id` (CIBA
§10.1), authenticating as in §1.5.

| State | Answer |
|---|---|
| Waiting | `authorization_pending`; `slow_down` when polled faster than `interval` |
| Denied | `access_denied` |
| No answer in time | `expired_token` |
| Unknown, of another caller, or already redeemed | `invalid_grant` |
| Approved | an access token (§5.4) and a refresh token |

A caller that receives `slow_down` waits at least 5 seconds more between polls from then on (CIBA §11).

- An `auth_req_id` is redeemed once.
- While the approval is valid, the caller obtains further access tokens with the refresh token (RFC 6749 §6),
  authenticating as in §1.5. A `scope` parameter narrows; a scope that was not approved is refused with
  `invalid_scope`.
- The refresh token is of no use without the caller's key (`invalid_client`), nor to another caller (`invalid_grant`).
- A new request that the standing approval already covers is approved without asking the owner again. It covers a
  request from the same caller, for the same resource, whose scopes are among the approved ones and whose details are
  the same or narrower (§5.6). The `binding_message` of such a request is shown to nobody.
- A refresh token does not rotate and has no lifetime of its own: it is valid while the approval is.
- After the approval expires or is withdrawn, the authority MUST NOT issue tokens for it.

### 5.4 The token

The access token is the one of §1.4, with:

| Claim | Value |
|---|---|
| `sub` | the owner: `<issuer of her identity provider>#<her sub there>` |
| `sub_id` | the same in parts, in the `iss_sub` format of RFC 9493 §3.2.3 |
| `act` | who is acting: `{ "sub": "<the caller's client_id>" }` (RFC 8693 §4.1) |
| `client_id` | the caller that asked for the token |
| `scope` | what was approved |
| `authorization_details` | the approved details, when there are any (RFC 9396 §9.1) |
| identity claims | those open for the resource (§7.1), as the person's provider said them in the sign-in that approved, by their ID Token names (RFC 9068 §2.2.2), each value a string: `email` only with `email_verified: true`, and `phone_number` only with `phone_number_verified: true`. None unless opened |

It MUST NOT outlive the approval. The form of `sub` is a declared convention, as in §3.4.

### 5.5 A narrower token, and the chain

Both are a token exchange (RFC 8693 §2.1) at the token endpoint, with the caller authenticating as in §1.5.

| Parameter | Value |
|---|---|
| `grant_type` | `urn:ietf:params:oauth:grant-type:token-exchange` |
| `subject_token` | an access token of this authority |
| `subject_token_type` | `urn:ietf:params:oauth:token-type:access_token` |
| `requested_token_type` | `urn:ietf:params:oauth:token-type:access_token` |
| `resource` | for the chain, REQUIRED: the resource the caller goes to. For a narrower token, optional: if present, the resource of the token |
| `scope` | optional |
| `authorization_details` | optional |

- **Narrower.** When the caller exchanging the token is the one it was issued to, the new token is for the same
  resource, with a `scope` that is a subset, `authorization_details` that are the same or narrower (§5.6), and an
  expiry that is not later. The other claims are kept; identity claims, while they are still open for the resource
  (§7.1).
- **The chain.** When another caller exchanges it, the token MUST be one issued for a person: it carries `act` and
  `sub_id` (§5.4). That caller MUST hold its own approval from the same person for the resource it names. The new
  token carries `act: { "sub": <this caller>, "act": <the act of the token exchanged> }`, is limited to that caller's
  approval, carries the identity claims of that approval (§5.4), and does not outlive the token exchanged.

The authority does not check that the caller exchanging a token was the one that token was meant to reach: holding it
is enough to continue the chain, within the exchanging caller's own approval. A caller gains no access that way. It
can put itself after an actor that never called it, which is why the nested actors carry no authority (§5.7).

| Case | `error` |
|---|---|
| A scope the token, or the caller's approval, does not have | `invalid_scope` |
| A narrower token for another resource; a chain towards a resource the caller holds no approval for | `invalid_target` |
| Details that are not the same or narrower | `invalid_authorization_details` |
| A `subject_token` this authority did not issue; another caller's token that does not say on whose behalf | `invalid_request` |

With `requested_token_type` omitted or `urn:ietf:params:oauth:token-type:jwt`, the exchange is the one of §3.2.

### 5.6 Authorization details

The type of an authorization detail is defined by the receiver. The authority does not know the types: it shows each
detail to the owner as it is, carries it into the token, and compares two details with one rule for all types. A
detail is the same or narrower than another when it has the same `type` and the same members; in the members RFC 9396
§2.2 defines as lists (`locations`, `actions`, `datatypes`, `privileges`) it has a non-empty subset; and in every other
member it has the same value. A list of details is the same or narrower than another when each of its details is the
same or narrower than one of the other's.

Details do not replace `scope`, and the authority does not relate the two. How a receiver combines them is part of its
definition of the type.

**This departs from RFC 9396 §5**, which requires an authorization server to refuse types it does not know. The
authority does not publish `authorization_details_types_supported`. A receiver MUST validate the details it receives
against its own definition of the type.

### 5.7 Receivers

- A request is made for a person only when the token carries `act`. Then `sub_id` names the person and `act.sub` who is
  acting for her. A token with `sub_id` and no `act` is the one of §3.4.
- In a token for a person, `scope` is the most the caller may do for her. It does not say that she may do it. A
  receiver MUST decide with what that person may do there at that moment (§7.1), and MUST NOT let a request through on
  its `scope` alone: an authority acts for anyone its people provider authenticates.
- Actors nested inside `act` say who called the current actor. They are informational: a receiver MUST NOT decide
  access on them (RFC 8693 §4.1).
- `authorization_details` carry the detail. A receiver that does not understand a detail it is given MUST NOT treat the
  request as allowed by it.

### 5.8 Evidence

Tested on 2026-11-28 with the reference implementation as the authority. Test: `interop/por-cuenta.mjs`.

| Other party | What happened |
|---|---|
| A caller written with oauth4webapi, a certified OAuth library, and nothing else | asked through CIBA, polled, refreshed and exchanged with the library's own functions; the library accepted every response |
| Keycloak 26.8.2 as the owner's identity provider | the owner signed in to approve; the caller, running the approval itself with a "yes" flag, was refused |
| HashiCorp Vault 2.2.2, JWT auth | read who is acting: a role bound to `act.sub` let the agent in, and one expecting another actor refused it. It can also read the nested actor; §5.7 does not let anyone decide on it |
| The receiver of §2 | accepted the token, reported the person, the actors and the detail; with the narrower token allowed reading and refused writing |

Not tested: an authorization server other than the reference implementation issuing a token for a person with `act`;
a receiver enforcing a detail type.

## 6. The suite

`suite/run.mjs` tests an implementation from outside. It is given URLs, a caller's identifier and its key; it imports
nothing of the reference implementation and runs none of its commands. `suite/README.md` says how to run it.

- Every check names the section it tests. A MUST that is not met is a failure; a SHOULD, a warning.
- What only a person or an operator can do —approve, deny, withdraw, replace a key— the suite announces and waits for.
- What it could not test it reports as not tested, with the reason. That is not a pass.
- It answers two questions separately: whether a receiver of this profile can approve this issuer (what §1.1 to §1.4
  ask of any issuer), and whether this is an implementation of the profile.

### 6.1 Results

Run on 2026-12-06, told to wait for a token to expire. Test: `interop/suite.mjs`, and
`interop/receptor-python.mjs` for the last row.

| Under test | Passed | Failed | Warnings | Not tested |
|---|---|---|---|---|
| The reference implementation: two authorities, a receiver, an owner who signs in through Keycloak | 169 | 0 | 0 | 4 |
| Keycloak 26.8.2 as the issuer, with the reference receiver | 64 | 10 | 1 | 6 |
| The Python receiver of §2.5, with a reference authority; section 2 only | 21 | 0 | 0 | 2 |

The four not tested with the reference implementation are the three of §6.2 and section 8, which is run against a
deployment that has an API key (§8.5).

**Keycloak** was given one client whose only change from the defaults is the RFC 9068 header type.

- It met all 15 checks of what a receiver relies on, and the receiver accepted its tokens. A receiver of this profile
  can approve it.
- It is not an authority of this profile. The 10 failures are all in §1.4 to §1.6:
  - it signs with RS256 unless a client setting says ES256 (§1.4);
  - it ignores `resource` and uses the audience from its configuration, so it issued a token with no `resource`, with
    a malformed one, and for a resource nobody granted; a repeated `resource` it refuses with `invalid_request`
    (§1.6);
  - it accepts a caller's assertion whose audience is the token endpoint, one that expires more than 300 seconds
    ahead, and one with `typ: JWT`; a secret in the `Authorization` header gets a 400 with no challenge (§1.5).
- The warning: it signs with a new key the moment it has one (§1.3).

### 6.2 What the suite cannot see

- **Three things cannot be provoked from outside**, and are covered only by each implementation's own tests: a grant
  that expires too far ahead or whose `iat` is out of bounds, a token bound to a key, and an issuer that cannot be
  reached. An expired token is tested only when the run is told to wait for one.
- **Section 4.** How an authority is administered travels through no protocol.
- **What an implementation refrains from.** That it does not contact an issuer nobody approved is tested: the suite
  listens. That it never signs more than was granted, that an approval never exceeds 90 days, what a receiver does
  with a detail it does not understand, that a receiver decides with what the person may do and not on `scope`
  alone (§5.7), and that it does not recognize a person by an address that is not verified (§2.4), are not.
- **What happens in the person's browser** (§7.4). The suite sees what comes back to the caller. That the request is
  bound to the browser that opened it, that the page shows what §7.4 lists, and that the sign-in carries the digest
  of the act, it does not see: the person's browser and the people provider are hers.

## 7. Acting for a person of an organization

An organization has many people, and each wants her AI agent, or any application she picks, to use what the
organization has with what she can do there. The caller is software the authority never registered —the authority
the person chose, or any OAuth client—, which presents itself with its client ID metadata document
(`draft-ietf-oauth-client-id-metadata-document`, CIMD below); or a caller the authority registered, such as the
organization's own application (§7.2). The person consents with the authorization code and PKCE (OAuth 2.1,
`draft-ietf-oauth-v2-1`) on a page of the authority. The token is the one of §5.4.

### 7.1 The people of an authority

- An authority MAY name **a people provider**: an OpenID Provider. It then acts for anyone that provider
  authenticates. Of each person it keeps the provider's issuer identifier and her `sub` and, within an approval, the
  identity claims she approved to share (below): no list of members, no password.
- The owner MAY say which of the provider's people the authority acts for: everyone it authenticates, the default; only
  its owners, as they are when the person signs in, which holds when the people provider is the owners' provider
  (§4); or the people whose ID Token meets conditions on its claims. A condition names a claim and a value: the claim
  equals it or, when it is an array, contains it. With several conditions, all of them hold. How a condition is
  written is each authority's own interface; this profile does not define it.
- The condition is evaluated each time a person signs in to consent (§7.4), with what the provider said in the ID
  Token that time. Nothing of the person is kept to evaluate it.
- A person who does not meet it does not consent: the page tells her why, and the caller receives `access_denied`.
- What was approved is not evaluated again when tokens are issued: it lives until it expires or is withdrawn, as when
  someone leaves. The receiver decides. The page of §7.7 does not apply the condition: what a person approved she sees
  and withdraws always.
- An authority whose people provider authenticates anyone who signs up SHOULD have a condition, or act only for its
  owners.
- Being a person does not make her an owner. The owners administer the authority (§4); a person only consents to
  what is hers.
- **The authority does not know what each person may do.** The receiver does. A token is a ceiling: the receiver
  decides with what the person may do at that moment, and what she may no longer do does not pass because the token
  says it. When someone leaves the organization, the provider stops authenticating her and receivers stop accepting
  her; the authority needs to know nothing.
- **What travels of a person.** An owner MAY open, per resource, claims of the person's ID Token, by the names they
  have there —`email`, `phone_number`, `preferred_username`, or one of the organization's own, such as an employee
  number—, for the tokens issued on a person's behalf for that resource (§5.4). It is an act of §4.2. She reads what
  the receiver publishes (`identity_claims_supported`, §2.4), or names the claims when it publishes nothing. By
  default none travels. The caller has no say: nothing in its request asks for one.
- These MUST NOT be opened: a claim of the token itself (`iss`, `sub`, `aud`, `exp`, `nbf`, `iat`, `jti`, `typ`,
  `client_id`, `scope`, `act`, `may_act`, `sub_id`, `authorization_details`, `cnf`); a claim of the ID Token that is
  not about the person (`auth_time`, `acr`, `amr`, `azp`, `nonce`, `at_hash`, `c_hash`, `s_hash`, `sid`, `events`,
  `_claim_names`, `_claim_sources`); a verification flag (`email_verified`, `phone_number_verified`), which travels
  with its claim; and a permission (`groups`, `roles`, `entitlements`, RFC 9068 §2.2.3): what she may do is the
  receiver's to decide.
- A claim travels when it is open for the resource and the provider said it in the ID Token of the sign-in that
  approved (§5.2, §7.4). Its value is a string: a number or a boolean is written as one, and anything else —an
  object, an array, an empty string— does not travel and counts as missing. `email` travels only with
  `email_verified: true`, and `phone_number` only with `phone_number_verified: true` (OpenID Connect Core §5.1), each
  with its flag; when the provider does not say so, the claim does not travel. That sign-in asks for `openid profile
  email`, and also `phone` when `phone_number` is open for the resource (§4.3; OpenID Connect Core §5.4): a claim no
  scope asks for, such as one of the organization's own, is missing unless the provider puts it in the ID Token
  anyway.
- **The authority keeps what she approved to share** with that approval, because a later token is issued without her
  (§5.3, §7.6). When the approval is withdrawn they are deleted with it, and when it expires they are no longer used
  and are deleted. A token carries only those still open for the resource: when the owner closes a claim, later
  tokens no longer carry it, and if she opens it again, the approvals that shared it carry it again. A claim opened
  after the person approved travels from her next approval, and so does a value that changed at the provider.
- The authority is still not an OpenID Provider: no request with the `openid` scope is accepted, and no ID Token is
  issued.

### 7.2 Client ID metadata documents

A caller nobody registered uses as its `client_id` the URL of a document that says who it is, where it returns and,
if it has them, its keys (CIMD §3 and §4). The authority:

- MUST accept as such a `client_id` only an `https` URL with a path other than `/`, no userinfo, no fragment and no
  `.` or `..` segments, and compare it as a string. It reads that exact URL; a URL that a parser would rewrite is
  refused. It SHOULD refuse one equal to its own issuer identifier or to one of an authority it approved (CIMD
  §10.1).
- MUST NOT fetch that URL, or any URL the document names, when it resolves to a special-use address (RFC 6890): the
  loopback interface, private networks, link-local and documentation ranges, among others. It checks every address
  the name resolves to and connects to the one it checked. An operator MAY allow private and loopback addresses on
  purpose, for a laboratory (CIMD §10.7); an authority MUST NOT do it by default.
- MUST NOT follow redirects, MUST treat any status other than 200 as a failure, and SHOULD read at most 5 kilobytes
  (CIMD §10.11) and give up after a few seconds. It asks for `application/json` and sends no cookies and nothing of
  the person (CIMD §11.1).
- MUST refuse a document whose `client_id` is not the URL it was fetched from, one that carries `client_secret`,
  names a shared-secret authentication method, carries a private key, or has both `jwks` and `jwks_uri` (CIMD §4.1).
- Reads how the caller authenticates from `token_endpoint_auth_methods_supported`, or from `token_endpoint_auth_method`
  when the list is absent; with neither, it is `none` (CIMD §5). When the document lists `private_key_jwt`, the
  authority MUST require it, with a key from `jwks` or from `jwks_uri`, and a document that lists it with no keys is
  refused. A document that lists neither `none` nor `private_key_jwt` is refused.
- Requires that `grant_types` include `authorization_code` and `response_types` include `code`, with the RFC 7591
  defaults when they are absent, and that `redirect_uris` list at least one absolute URI with no fragment. It issues a
  refresh token only to a caller whose `grant_types` include `refresh_token`.
- MAY keep a valid document as long as its `Cache-Control` or `Expires` says, between a minimum and a maximum of its
  choosing; it MUST NOT keep an invalid one. When a fetch fails for a reason that may pass, it MAY go on with the copy
  it kept (CIMD §6.1, §6.2).

A document that cannot be read or is not valid is refused as `invalid_client`. At the token endpoint, a fetch that
failed for a reason that may pass is a 503 with `temporarily_unavailable`.

**The callers nobody registered get only what was opened to them.** The authority's owner makes, per resource, a
grant to all of them together, and MAY make one to a single caller, named by the URL of its document. On a resource,
the ceiling of a caller is its own grant when it has one, and otherwise the one to all of them. The two are not added:
the more specific one wins, also when it allows less. A grant to a document does not register its caller: its keys
and redirect URIs still come from the document. Without either grant, the answer is `invalid_target` (RFC 8707 §2):
what fails is the resource asked for, not the caller, as in §1.6. Whatever a person approves never exceeds the
ceiling. Approvals keep being limited by it after they were given:
narrowing it narrows the tokens issued from then on, and withdrawing it stops them (§7.6). There is no dynamic
registration (RFC 7591): no record is kept of a caller that came by.

**A registered caller asks for a person too.** The owner registers its redirect URIs —absolute, with no fragment and
no userinfo— as an act that requires her presence (§4.2). Its ceiling on a resource is a separate grant **for
people**: what it may ask of a person there. It is not the caller's own grant: a caller may act for people with no
access of its own, and the other way round; and the grant to unregistered callers does not apply to it. Without a
grant for people on that resource the answer is `invalid_target`, also when it has a grant of its own. It
authenticates with its key (§1.5) when it redeems the code and when it refreshes, and its refresh token does not
rotate (§7.6). Narrowing or withdrawing its grant for people narrows or stops what was approved, as for a document;
withdrawing the caller stops it. A caller that authenticates with an API key (§8) asks only for itself and has no
redirect URIs. This is the registered client of OAuth and asks nothing new of any standard.

A caller identified by its document uses the authorization code (§7.5), the refresh token (§7.6) and the revocation
endpoint (§7.6). One that authenticates with its key also exchanges tokens for a narrower one, or along a chain (§5.5);
it does not obtain a grant for another authority (§3.2), which is refused with `unauthorized_client`. For every other
grant it is an unknown caller: `invalid_client`.

### 7.3 The authorization request

The authorization endpoint takes the request of OAuth 2.1 §4.1.1 in the query:

| Parameter | Value |
|---|---|
| `response_type` | `code` |
| `client_id` | the URL of the caller's document, or the identifier of a caller the authority registered with redirect URIs (§7.2) |
| `redirect_uri` | one of the caller's redirect URIs —those of its document, or those registered for it— as an exact string, except for the port of a loopback redirect (below). OPTIONAL when the caller has exactly one |
| `code_challenge`, `code_challenge_method` | REQUIRED; the method is `S256` |
| `resource` | REQUIRED, exactly one (RFC 8707) |
| `scope` | OPTIONAL. Without it, the person is offered the caller's whole ceiling on that resource (§7.2). It MUST NOT contain `openid` |
| `authorization_details` | OPTIONAL. RFC 9396, as in §5.6 |
| `state` | OPTIONAL; returned as it came |

A parameter other than `resource` MUST NOT appear twice. A request object (RFC 9101) or a pushed request (RFC 9126) is
not accepted.

**Loopback redirects.** When the document lists an `http` redirect URI on the loopback interface, the authority MUST
accept it with any port (RFC 8252 §7.3, OAuth 2.1 §8.4.2): the caller listens on whatever port it got. The scheme, the
host, the path and the query are compared as strings. The host is the one the document says: the IP literals
`127.0.0.1` and `[::1]`, and also `localhost`, which OAuth 2.1 §8.4.2 does not recommend to callers and several
publish anyway. A document that lists `localhost` does not admit `127.0.0.1`, nor the other way round, and the
authority does not apply this to a host the document did not list. The same holds for the redirect URIs registered
for a caller.

The authority validates the caller and its `redirect_uri` first. **What fails until then MUST NOT be sent back**: it
is told to the person on the page, with status 400, and nothing is redirected (OAuth 2.1 §4.1.2.1). That covers a
`client_id` that is neither a registered caller nor a valid document URL, a document that cannot be read or is not
valid, a `redirect_uri` the caller does not have, and those two parameters repeated. It also covers a registered
caller with no redirect URIs, and one that authenticates with an API key (§8): neither can use this endpoint, which is
`unauthorized_client`, told and not sent.

Everything after that goes back to the caller's `redirect_uri` as an error response, with `state` and `iss` (RFC
9207):

| Case | `error` |
|---|---|
| `response_type` other than `code` | `unsupported_response_type` |
| No `code_challenge`, a method other than `S256`, a malformed challenge, a repeated parameter, a request object | `invalid_request` |
| `resource` missing, repeated or malformed, or one the authority serves itself | `invalid_target` |
| A `scope` with `openid`, or one beyond the caller's ceiling on that resource (§7.2) | `invalid_scope` |
| `authorization_details` that are not valid (§5.1) | `invalid_authorization_details` |
| Nothing opened on that resource, to the caller's document or to all unregistered callers; for a registered caller, no grant for people on that resource | `invalid_target` |
| The person declines (§7.4) | `access_denied` |
| The person who signed in is not one the authority acts for (§7.1) | `access_denied` |

### 7.4 Showing, then signing in

The order is the reverse of the usual consent screen: **the person reads the act on the authority's page, chooses, and
only then signs in.**

1. The page shows who asks —the host the document was read from, its `client_id`, and the `client_name` and
   `client_uri` it publishes, each marked as said by the caller (CIMD §10.6, §10.10)—, that the authority did not
   register it and whether its ceiling is the grant to its document or the one to all unregistered callers (§7.2), on
   what resource, with which actions and details, and where it returns. Of a registered caller it says that this
   authority registered it, with the name its owner gave it, and nothing is marked as said by the caller. When
   identity claims are open for the resource (§7.1), it also says which ones the resource will receive —by name, and
   `email` and `phone_number` only if the provider verified them— and that the caller sees them too. It cannot show
   their values: the provider says them when she signs in. All of it goes into the digest of step 3.
2. The person chooses fewer actions if she wants, and until when the approval is valid: 7 days if she does not say,
   never more than 90. Or she declines, and the caller gets `access_denied` without anyone signing in.
3. Then she signs in at the people provider, with the rules of §4.3: `max_age=0`, and a `nonce` that begins with the
   digest of what she saw and chose. The provider returns her to the authority, at its issuer URL, not to the loopback
   interface. The authority validates the ID Token as §4.4 says, except that the person is whoever the provider
   authenticated, and not necessarily an owner. She has to be one the authority acts for (§7.1).
4. If a claim shown in step 1 was not said by the provider, or is not verified, the authority tells her so before
   issuing the code: the resource will not be able to recognize her by it. She continues, and the token goes without
   it; or she does not, and the caller receives `access_denied`. When nothing is missing there is no such step.
5. The authority sends the caller back to its `redirect_uri` with `code`, `state` and `iss` (RFC 9207).

What returns from the provider so proves that someone signed in for **that** act, and who. For this flow it closes the
limit of §4.5: whoever signs in sees what she approves.

The request MUST be bound to the browser that opened it, from the page to the provider and back: with no browser that
proves it, no choice is accepted, no return from the provider is used, and no code is issued. The reference
implementation sets a cookie with the `__Host-` prefix, `Secure`, `HttpOnly` and `SameSite=Lax`, which a top-level
return from the provider carries and a form posted from another site does not, and checks `Origin` on the form.

The page MUST NOT be framed by another site (OAuth 2.1 §7.11) and MUST NOT be stored (`Cache-Control: no-store`). It
does not show the caller's `logo_uri`: CIMD §10.9 requires the authority to fetch and serve it itself first.

### 7.5 The code and the token

- A code is valid once, for 60 seconds, for that caller, that `redirect_uri` and that `code_challenge`. The token
  request (OAuth 2.1 §4.1.3) carries `code`, `code_verifier` and the caller's authentication (§1.5); `redirect_uri`,
  if present, MUST be the one of the request, and `resource`, if present, the one approved.
- A code presented by another caller, with another verifier or after it expired is refused with `invalid_grant`. When a
  code is presented again and everything else is in order, the authority MUST refuse it and SHOULD withdraw what it
  gave (OAuth 2.1 §4.1.3 and §7.5.3).
- What the code gives is an approval like the one of §5: it expires, and while it lives the caller obtains further
  access tokens with its refresh token. Each consent is an approval of its own. Many installations of one public
  caller share a `client_id`, and one person's consent on one of them does not end the approval of another.
- The access token is the one of §5.4: `sub` is `<issuer of the people provider>#<her sub>`, `sub_id` the same in
  parts, and `act` names the caller, `{ "sub": "<the document URL, or the registered client_id>" }`. Receivers read
  it as in §5.7. Its `scope` is
  what she approved that is still within the caller's ceiling on that resource (§7.2).

### 7.6 Refresh tokens, narrowing and revocation

| The caller | Authenticates with | Its refresh token |
|---|---|---|
| with a key: in its document, or registered | `private_key_jwt` (§1.5) | as in §5.3: it does not rotate, and it is of no use without the key |
| public, with no key | `none` | it rotates on every use; using an old one withdraws the approval (OAuth 2.1 §4.3.1) |

- A refresh by a public caller MUST name it in `client_id`, and is refused with `invalid_client` when it does not.
- A refresh token that rotated is valid once. The response carries the next one. When one that was already used comes
  back, someone else holds it: the authority MUST refuse it with `invalid_grant` and withdraw the approval, so the
  latest one stops working too.
- A refresh request that fails for any other reason does not spend the token.
- `scope` narrows a refresh, as in §5.3. A caller with a key also narrows with a token exchange (§5.5); a public one
  does not exchange.
- When the caller's ceiling on that resource (§7.2) no longer includes any approved action, a refresh is refused with
  `invalid_grant`.
- A caller withdraws its refresh token at the revocation endpoint (RFC 7009), authenticating as at the token endpoint,
  and with it the approval it belongs to. A token the authority does not know is answered with 200. One issued to
  another caller is refused with `invalid_grant`. An access token is refused with `unsupported_token_type`: it cannot be
  withdrawn, and expires within its short life (§1.4).

### 7.7 Seeing and withdrawing what was approved

A person withdraws what she approved without going through the caller or the owner. No standard defines a page for
this: OAuth defines how a caller withdraws its own token (RFC 7009), and FAPI Grant Management is an API for callers,
not for the person. This profile declares a small convention.

- An authority with a people provider MUST serve that page at `<issuer>/oauth/approvals`. The address is fixed: no
  metadata member of RFC 8414 or OpenID Connect Discovery names such a page, and this profile does not invent one. The
  consent page of §7.4 says where it is.
- To see it, the person signs in at the people provider with the rules of §4.3: `max_age=0`, and a `nonce` that
  begins with the digest of what the page told her she was about to do. Like the consent, she reads that before
  signing in.
- She sees only what she approved, by the issuer and `sub` the provider gave: for each approval, who acts —the URL of
  its document and what the document says of itself, marked as said by it, or the name of a registered caller—, on
  what resource, with which actions, since and until when.
- She withdraws one approval or all of them. Withdrawing is what the owner's withdrawal does: the approval ends, and
  with it its refresh tokens; an access token already issued lives out its short life (§1.4).
- After signing in, she may withdraw for a few minutes without signing in again. That visit MUST be bound to the
  browser that signed in, as the consent is (§7.4). A request that changes something MUST NOT be a GET, and the form
  is refused when it comes from another site.
- The page MUST NOT be framed by another site and MUST NOT be stored, as the page of §7.4.

### 7.8 Metadata

An authority with a people provider adds to its RFC 8414 metadata:

| Member | Value |
|---|---|
| `authorization_endpoint` | its authorization endpoint |
| `response_types_supported` | `["code"]` |
| `code_challenge_methods_supported` | `["S256"]` |
| `grant_types_supported` | includes `authorization_code` and `refresh_token` |
| `token_endpoint_auth_methods_supported` | `["private_key_jwt", "none"]` |
| `authorization_response_iss_parameter_supported` | `true` (RFC 9207) |
| `client_id_metadata_document_supported` | `true` (CIMD §8) |
| `revocation_endpoint`, `revocation_endpoint_auth_methods_supported` | RFC 7009; the same methods |

### 7.9 Evidence, and what this does not cover

The interoperability test of this section is `interop/por-una-persona.mjs`: a caller written with oauth4webapi, a
certified OAuth library, with its document at an https URL; Keycloak as the people provider; and the suite's section 7
against the same deployment, which plays the person also on the page of §7.7.

Which people an authority acts for, and the registered caller, are tested by `interop/las-personas.mjs`: Keycloak
(26.8) as the people provider, putting the groups of each person in her ID Token; and oauth4webapi as a registered
caller, which redeems with its key and refreshes without rotation. Not tested: a provider that says the groups
somewhere other than the ID Token, where a condition has nothing to read; and the suite has no checks for a
registered caller yet.

How a receiver recognizes the person (§2.4, the identity claims of §7.1) is tested by
`interop/reconocer-a-la-persona.mjs`: Keycloak 26.8.2 as the people provider, giving each of its clients its own
`sub` (its pairwise subject mapper) and putting an employee number of the organization in the ID Token; one person
whose address it verified and one whose address it did not; a registered caller; and a receiver written with a JOSE
library and nothing of this project, which knows its people by e-mail address and publishes
`identity_claims_supported` with `email`. With nothing opened, the token carried no identity claim, its `sub` was not
Keycloak's own identifier for her, and the receiver did not know the person. The owner read what the receiver
publishes and opened the address and the employee number, which the receiver does not publish; `sub` and `scope`
could not be opened. The page named the claim and who sees it, without its value, and with everything said and
verified there was no further step. The token carried `email` with `email_verified: true` and the employee number;
the receiver recognized her by the address the first time and kept her `sub`. With the address closed, a refreshed
token went without it and the receiver recognized her by `sub`; opened again, the next refresh carried the address
she had approved. Withdrawn, the approval gave no more tokens and the authority no longer kept what she had shared.
The person whose address was not verified was told so before the code, together with the employee number the
provider did not say: when he declined the caller received `access_denied`, and when he continued the token went
without the address and the receiver did not recognize him.

An MCP client from outside this project was run against it too: the official MCP SDK for TypeScript (1.32.2), its
`Client` with its Streamable HTTP transport and its `OAuthClientProvider`, presenting a client ID metadata document
and nothing else, against an MCP server with its own resource (RFC 9728, `resource` = the server's URL), written with
the same SDK in a receiver built without the reference implementation. No code of this project took part in the
flow; the test only played the person and the application around the SDK. The SDK discovered the resource and the
authority, used the document as `client_id` without registering, asked for the scope of the challenge with PKCE and
`resource`, refreshed and kept going after rotation, and stopped receiving tokens once the person withdrew it on the
page of §7.7. What it does not do, all of it on the side of the SDK:

- **It does not check `iss` (RFC 9207) or `state` on the return.** Its `finishAuth` takes only the code; the
  application has to check both before handing it over, as §7.5 expects of a caller.
- **On `insufficient_scope` it refreshes instead of asking.** With a refresh token at hand, a 403 that names a wider
  scope makes it refresh; a refresh cannot widen the scope (RFC 6749 §6), the retry gets the same 403, and it gives up
  with «Server returned 403 after trying upscoping». The MCP authorization specification asks for a new authorization
  with the scope of the challenge; the SDK does that only when it holds no refresh token.
- **An error sent back to the redirect is not its business.** When the authority refuses a scope at the start
  (`invalid_scope` to the redirect URI, §7.2), the SDK has no call that takes it; the application reads it.

A wider scope that the person approves is a second approval, next to the first, and the page of §7.7 lists both.

What was run with the reference implementation:

| Test | What it covers |
|---|---|
| `interop/por-una-persona.mjs` | the test above, with the page of §7.7, a registered caller asking for a person and a person the authority does not act for: 66 of 66 on 2026-12-06 |
| `interop/reconocer-a-la-persona.mjs` | the identity claims, above: 20 of 20 on 2026-12-06 |
| `packages/authority/test/authorization.test.ts` | the core, with in-memory storage and documents: every refusal of §7.2 and §7.3, the choice, the code, rotation and its reuse, revocation, the grant to unregistered callers as a ceiling, the document cache; and the identity claims: what the token carries, the claims that cannot be opened, the missing and the unverified, what is kept and when it goes |
| `packages/cli/test/person.test.ts` | the authority served over https with a fake OpenID Provider and documents served on this machine: the page and its headers, the binding to the browser, the return from the provider, the code, rotation, revocation, the refusal to fetch from special-use addresses, and the page of §7.7: only her approvals, withdrawing without signing in again, the visit bound to the browser; and the identity claims, from the page to the token |
| the MCP client above (`deployer`, `full/workloads/torfax/local/cliente-mcp.mjs`, outside this repository) | 17 of 17 on 2026-11-30, with Keycloak as the people provider: discovery, the document, the code, a call where the receiver reads the person and, in `act`, the document; the wider scope, rotation, a caller with nothing of its own refused `invalid_scope`, and the withdrawal on the page of §7.7 |

Not covered:

- **The caller the receiver sees is the one that asked.** A chain of authorities is not represented.
- **Binding a public caller's tokens to a key** (DPoP, RFC 9449) is planned: receivers would have to ask for the
  proof.
- **How many actions.** A token cannot carry hundreds; a receiver with a fine-grained matrix publishes coarse actions
  or uses details (RFC 9396).
- **The login of each system.** The person signs in with the organization's provider, once, to consent; whether a
  system's own screens accept that login is not part of this profile.

## 8. A caller that cannot sign

Some systems will not sign an assertion. Some can do OAuth with a client secret and nothing more; others can only send
a fixed header with every request. This section gives them a way in that changes nothing for receivers: the authority
gives such a caller an **API key**, and what reaches a receiver is still the token of §1.4.

A caller uses the first of these that it can:

| | The caller can… | It authenticates with | Where |
|---|---|---|---|
| 1 | sign with a key of its own | `private_key_jwt` | §1.5 |
| 2 | present the identity the place it runs gives it (a cluster, a continuous integration) | that token as the assertion, at an authority that approved its issuer | §3.3 |
| 3 | do OAuth with a client secret | its API key, as the client secret | §8.2 |
| 4 | send a fixed header | its API key, to the gate | §8.3 |

Row 2 is §3.3 as it stands. It was tested with a cluster as the issuer (§3.6), not with a continuous integration.

An API key is the last resort, not an alternative: it travels with every request, and whoever copies it uses it until
it is withdrawn. That is why it opens only what its caller was granted and never leaves its authority.

### 8.1 The API key

- The authority generates it. It MUST have at least 256 bits from a cryptographically secure source (RFC 6749 §10.10
  asks for at least 128). Nobody chooses it.
- The authority keeps a digest of it, not its value, and compares in constant time. The value is shown once, when it is
  created.
- It carries an identifier, so the authority finds it without comparing it with every other, and a prefix that marks
  it as one, so a secret scanner tells it apart. It contains no `.`: it cannot be taken for a JWT. It uses only
  characters that a bearer token (RFC 6750 §2.1) and the password of HTTP Basic (RFC 7617) carry as they are.
- It belongs to one registered caller. A caller is of one kind, with a key or with API keys, and does not change kind:
  a caller with a key is never accepted a secret (§1.5).
- A caller MAY have several, so that one is replaced without a gap. An API key MAY expire. The authority says, for each,
  when it was last used, and never its value.
- Creating and withdrawing one is an act of §4.2: when the authority has an owner, it requires her presence.
- **A caller with API keys asks only for itself**, with the request of §1.6. Every other grant —acting for the owner
  (§5) or for a person (§7), a refresh token, a token exchange, which is how a caller goes to another authority (§3.2)—
  is refused with `unauthorized_client`, after the caller is authenticated: what fails is the grant, not who asks. The
  weakest credential gets the smallest surface.
- It is not an access of its own. It opens what the owner granted its caller, like any caller's key.

### 8.2 At the token endpoint

A caller that can do OAuth with a client secret asks for its token like any caller, and needs no gate.

- It authenticates with `client_secret_basic` or `client_secret_post` (RFC 6749 §2.3.1): its `client_id` and its API
  key. In HTTP Basic, both are form-encoded first (RFC 6749 appendix B). The authority MUST accept both: RFC 6749 asks
  for Basic, and the current OAuth 2.1 draft for the body.
- One method per request (RFC 6749 §2.3): a request with the key in both places, or with an assertion as well, is
  refused with `invalid_request`.
- The request is the one of §1.6, with nothing new: `client_credentials` and one `resource`. So are its errors. A key
  that is unknown, expired, withdrawn or of another caller is `invalid_client`: a 401 with a `Basic` challenge when it
  came in the `Authorization` header (RFC 6749 §5.2), and a 400 otherwise.
- The authority MUST limit failed attempts (RFC 6749 §2.3.1 asks it to protect the endpoint against brute force). An API
  key cannot be guessed; the limit keeps anyone from loading the authority by trying. Past the limit, an attempt that
  fails is answered 429 with `temporarily_unavailable` and `Retry-After`. **The limit MUST NOT refuse a valid API key:**
  the identifier inside a key is not a secret, and a limit that locked the key would let anyone who saw the identifier
  lock out its caller. Limiting by origin is the deployment's.
- While it has a caller with API keys, the authority's metadata lists `client_secret_basic` and `client_secret_post` in
  `token_endpoint_auth_methods_supported`. An authority that never gave one does not announce shared secrets.

### 8.3 The gate

For a caller that can only send a header. **The gate acts as the caller:** it is the authority making, for that caller,
the request of §8.2 the caller cannot make.

- It stands in front of one resource, and is told which one.
- It takes the API key as any system sends it: `Authorization: Bearer <API key>` (RFC 6750 §2.1), or `Authorization:
  Basic` with the API key as the password (RFC 7617); when there is a user name, it is the caller's `client_id`.
- **Never in the URI** (RFC 6750 §2.3), **and nowhere else in the request.** An API key in the query, in another
  header, as the user name of Basic, or in an `Authorization` header that is not one of the two forms above is refused
  with 400 `invalid_request`. The gate MUST NOT pass on a request in which it finds an API key it did not exchange.
- It passes the request with `Authorization: Bearer <token>`: the token of §1.4, of that caller, for that resource,
  with what it was granted there. **The API key does not pass the gate.** A receiver never sees it.
- **What is not an API key passes as it came:** a token of this profile, any other credential, or nothing. The same
  address serves a caller that speaks this profile and one that does not.
- It answers an API key that is not valid as a receiver would (§2.4): 401 with `error="invalid_token"` when it is
  unknown, expired or withdrawn; 403 with `error="insufficient_scope"` when its caller has nothing on that resource. The
  challenge points to the receiver's metadata (`resource_metadata`, RFC 9728 §5.1). Two `Authorization` headers are a
  400.
- **Withdrawing an API key stops the next request.** A token that already went through lives as long as §1.4 lets it.

There are two ways to put the gate in front of a receiver, and they decide the same:

| Way | What goes through the authority | For |
|---|---|---|
| the authority receives the request and passes it on | the whole request | trying it, and small deployments |
| the deployment's proxy asks the authority before passing the request | only the headers | production: the content does not go through the authority, and TLS is the proxy's |

The second is the pre-request that common proxies already make (nginx `auth_request`, Caddy `forward_auth`, Traefik
ForwardAuth, Envoy `ext_authz`). No standard defines it, so this profile does not either: it says what goes into the
gate and what comes out, and the form of the pre-request is each implementation's. The reference implementation
answers it at `<issuer>/oauth/gate?resource=<resource>`, with any method: 200 with the `Authorization` the request
continues with —the same one, or the token—, or the refusal with its challenge. A proxy that can make the request of
§8.2 with what it received in `Basic` replaces the gate without knowing it.

### 8.4 Receivers

Nothing changes for them. The token is the one of §1.4, and a receiver already does not know how an issuer
authenticated a caller (§1); no claim says that it came from an API key. Who accepts the weaker credential is the owner
who gave that caller an API key, for what she granted it.

When tokens are bound to a key (RFC 9449, planned), one obtained with an API key will not be bound, and a receiver that
requires the proof leaves it out without knowing about API keys.

### 8.5 Evidence, and what this does not cover

Tested on 2026-12-06 with the reference implementation as the authority and the gate, waiting for an API key to
expire: 35 of 35. Test: `interop/con-una-clave.mjs`.

| Other party | What happened |
|---|---|
| oauth4webapi 3.8.9, a certified OAuth library | obtained tokens with `ClientSecretBasic` and with `ClientSecretPost`, with a `client_id` that has a `:` (form-encoded in Basic); was refused with another caller's key, a withdrawn one, an expired one, and for a resource with no grant. With Basic, its refusal came as a 401 with the challenge, as RFC 6749 §5.2 says |
| The Python receiver of §2.5, written without the reference implementation, behind the gate | accepted the token the gate put in place of the API key, given as a bearer token and as the password of Basic; accepted a token of this profile that came through the same gate; never saw the API key: it is not in anything it logged. The API key sent to it directly was `invalid_token` |
| A receiver written in Node with `jose`, answering with server-sent events, behind the gate | the response arrived as it was written, event by event; a token of this profile reached it byte for byte |
| The suite (§6), section 8, against the same authority and gate | 20 of 20; and the caller with a key was still refused a secret (§1.5) |
| nginx 1.27.5 with `auth_request`, in a container, asking the authority's gate before it passes each request | passed the request on with the token the gate answered, and the API key did not follow; once the API key was withdrawn, it answered the 401 with the gate's challenge |

After the API key was withdrawn, the next request through the gate was answered 401 and never reached the receiver.
An API key sent where it does not go —another query parameter, another header, the user name of Basic, another
scheme— was answered 400 by the gate, and ten failed attempts with a key's identifier did not keep the valid key out;
both in the reference implementation's own tests.
The caller with an API key was refused `unauthorized_client` when it asked on behalf of a person, for a refresh token
and for a grant for another authority.

Not tested:

- **A common proxy other than nginx.** Caddy, Traefik and Envoy were not tried; the README gives the configuration
  of Caddy and says what the other two take. With nginx, a 400 or a 429 from the gate was not tested: `auth_request`
  treats any answer other than 2xx, 401 and 403 as an error.
- A client library other than oauth4webapi, and an integration tool that only knows client secrets.
- The limit on failed attempts from outside: the suite does not provoke it; the reference implementation's tests do.

## 9. Security considerations

This section adds no mechanism. It says what each rule protects, in one place, and what the profile does not protect
against. The evidence of every rule it cites is in that rule's section.

### 9.1 What is assumed

- **TLS, everywhere** (§1.1). A token, an API key, a grant and a code are bearer values: they are safe only in
  transit that is.
- **The identity provider is trusted to say who signed in.** Whoever controls the owners' provider, or the client the
  authority is registered as there, can approve as an owner; the same holds for the people provider and every person.
  An authority is as strong as its provider. `acr_values` (§4.3) lets an owner require more of herself. The provider
  is also trusted for the identity claims that travel (§7.1), and for saying whether it verified an address.
- **The authority's machine is its operator's.** Presence protects an act, not the storage: a program that runs as an
  owner's user can write what the authority reads (§4.5). Recovering the authority from the machine (§4.1) is that
  same power, said and recorded instead of silent.
- **A receiver knows what each person may do** (§7.1). The authority does not.

### 9.2 Tokens

| Threat | What protects | What does not |
|---|---|---|
| A stolen access token | it expires within 3600 seconds, 300 by default (§1.4), and is for one resource (§1.6) | it is a bearer token until then. Binding it to a key (RFC 9449) is planned; receivers already check the proof (§2.3) |
| A receiver uses a token it was given at another receiver | `aud` names one resource, and every receiver checks it (§2.3) | along a chain, a caller that holds a person's token may continue it within its own approval (§5.5): nested actors carry no authority (§5.7) |
| One kind of JWT taken for another | every receiver requires `typ` `at+jwt` of an access token (§2.3); an assertion is accepted with its own `typ` or none (§1.5); the authority issues no ID Token | an authority does not look at the `typ` of a grant, on purpose (§3.3): what makes a JWT a grant is its issuer, its audience and its short life |
| A forged token | asymmetric signatures only; `none` and symmetric algorithms are refused (§2.3) | — |
| A withdrawn caller, grant or approval | no new token is issued | a token already issued lives out its life: a receiver verifies without asking (§1.4) |

### 9.3 Issuers and keys

- **A token cannot make a receiver call a server.** A receiver fetches only from issuers its owner approved, follows no
  redirects, and limits how often an unknown `kid` makes it fetch (§2.1, §2.2). The same holds between authorities
  (§3.3).
- **A compromised signing key** is replaced at once and no longer published (§1.3). A receiver that cached it keeps
  trusting it until it fetches again: up to 3600 seconds (§2.2). Nothing in this profile tells receivers sooner.
- **The answer of one authority taken for another's** is what `iss` in the authorization response prevents (RFC 9207,
  §7.3). A caller that does not check it is exposed (§7.9).

### 9.4 Callers

- **Its key** never leaves a caller. Its assertion names one audience, the issuer, lives 300 seconds at most and is
  spent once (§1.5).
- **An API key** (§8) is the weakest credential: it is copied in every request. It opens only what its caller was
  granted, for the caller itself; it does not cross to another authority; the gate never passes it on; and a limit on
  failed attempts must not lock out the valid key.
- **A caller nobody registered** (§7.2) says whatever it wants about itself. What protects is not its name: it is the
  ceiling the owner opened, the host its document was read from, shown as such (§7.4), and the exact match of its
  redirect URI. The authority reads that document without reaching private addresses, without redirects, and within
  a size and a time.
- **A code intercepted on its way back** is of no use without the verifier (PKCE `S256`, §7.3), also on the loopback
  interface, where another program may be listening.
- **A stolen refresh token** of a caller with a key is of no use without the key; of a public caller, it rotates, and
  its reuse withdraws the approval (§7.6).

### 9.5 The owner and the person

- **Presence binds a sign-in to one act.** `max_age=0` makes the provider authenticate her again, and the digest in
  `nonce` makes what comes back valid for that act and no other (§4.3, §7.4). A program holding her open session, a
  flag, or the return of an earlier sign-in approves nothing.
- **What she sees.** A person reads the act on the authority's page before signing in (§7.4). An owner still reads
  hers in a terminal, which a program running as her can imitate (§4.5).
- **Several owners.** Any owner approves any act, including adding and removing owners: an authority is as strong as
  the weakest of its owners' sign-ins. Only the owner a request names approves what is done on her behalf (§5.2).
- **The consent page** is bound to the browser that opened it, refuses forms from other sites and cannot be framed
  (§7.4, §7.7).
- **Who may consent.** An authority acts for anyone its people provider authenticates, unless its owners restrict it
  to themselves or to the people who meet a condition (§7.1). With a provider open to the public and no restriction,
  that is anyone: the only check left is the receiver's (§5.7).
- **Someone who left** keeps her approvals until they expire, 90 days at most. The provider stops authenticating her
  and the receiver stops accepting her; the authority is not told (§7.1).

### 9.6 Between owners

- The other authority is trusted for one thing: to say which of its callers is asking. It can name any of its own,
  and none of anyone else's (`<issuer>#<sub>`, §3.4). What each may do is granted here, caller by caller; approving
  an authority grants nothing (§3.1).
- A grant is a bearer value for one authority. It lives 300 seconds at most when an authority of this profile issues
  it, is accepted for 600 at most, and is spent once, with or without `jti` (§3.2, §3.3).
- An authority is approved by its issuer identifier and, when its certificate is not publicly trusted, its CA, after
  reading its metadata and keys (§3.1). Its later keys are trusted because they come from that address over that TLS.

### 9.7 Privacy

- **An access token is a JWT, and the caller can read it.** A caller that acts for a person learns her identifier at
  her provider (`sub_id`) and every identity claim open for that resource (§7.1). What she reads before approving
  says so (§5.2, §7.4). The claim is not hidden from the caller: an encrypted or opaque token would break
  verification without asking.
- **Her identifier is the same at every receiver** of every authority that names the same provider, unless the
  provider gives each of its clients a different `sub` (pairwise identifiers, OpenID Connect Core §8.1). Two
  organizations that use one public provider, or one caller that serves her at both, can tell she is the same person.
  An identity claim such as her address links her the same way, whatever the provider does with `sub`.
- **Of a person, the authority keeps** the provider's issuer, her `sub`, what she approved and, within that approval
  and while it lives, the identity claims she approved to share (§7.1). Of each of its owners it also records the
  name and the e-mail address the provider gave when she became an owner (§4.3): the address is one a caller may name
  her by in `login_hint` (§5.1).

### 9.8 Availability

- An authority that does not answer issues no tokens. Receivers keep verifying with the keys they hold, and answer 503
  when they cannot decide (§2.4). In front of a gate (§8.3), the authority is in the path of every request that
  carries an API key.
- Limiting requests by origin is the deployment's. The authorization endpoint makes the authority fetch a document
  (§7.2): a deployment SHOULD limit it.

### 9.9 Not protected against

A compromised identity provider. A program running as the owner on the authority's machine. A bearer token stolen
within its life. A signing key stolen, for as long as a receiver holds its copy. A receiver that decides on `scope`
alone. A caller that reads who the person is from her token. Denial of service.

## Planned, not yet written

| Section | Depends on |
|---|---|
| Showing the owners' acts (§4, §5) on the authority's page too, as §7.4 does for a person's consent; running the authority apart from their programs | the two limits of §4.5 |
| Issuing key-bound tokens (RFC 9449), also to bind the refresh token of a caller with no key (§7.6); receivers already verify them (§2.3) | an issuer and a verifier outside this project using them |

## Not covered by this version

A reader should not assume any of these from what is written above. Each needs its own section, and its own test.

- **A person approving from a device with no browser** (RFC 8628).
- **A person of another organization:** someone the people provider of this authority does not authenticate.
- **Notifications one system sends another,** signed so the receiver knows who sent them.
- **Connecting in one act what a publisher declares:** its callers, their keys and what they ask for. An authority
  registers each caller by hand.
- **Telling receivers that someone left, or that a key was compromised,** sooner than a token or a cached key expires.
- **Moving an authority** to another address.
- **Owners of more than one provider, acts that need more than one owner, and recovering an authority without its
  machine.**

## Appendix: departures and declared conventions

| Where | What | Why |
|---|---|---|
| §1.2 | Publishing OpenID Connect Discovery without being an OpenID Provider | verifiers that are given only an issuer URL look for its keys there |
| §1.2 | `response_types_supported: ["id_token"]` in that document, though no ID Token is issued | the document requires a value; it is the one issuers of workload tokens publish |
| §1.4 | Signing with ES256 only; RFC 9068 §2.1 requires support for RS256 | one algorithm, among those FAPI 2.0 allows. Receivers accept RS256 |
| §2.3 | Receivers require `sub`, `iat`, `jti` and `client_id`; RFC 9068 §4 does not | a caller is identified the same way whatever the issuer |
| §2.4 | `identity_claims_supported` in a receiver's RFC 9728 metadata: the ID Token claims it recognizes a person by | no standard says how a resource publishes how it recognizes its users; RFC 9728 §2 allows additional members. The name follows `scopes_supported` and RFC 9068's term *identity claims* |
| §3.2, §3.3 | MUST where the Identity Chaining draft says SHOULD: the subject token belongs to the caller that exchanges it; no refresh token | the stricter reading costs nothing here |
| §1.5, §3.3 | The token endpoint URL is not accepted as an audience of an assertion | RFC 10070; one audience for one authority |
| §3.4, §5.4 | `client_id` and `sub` of the form `<issuer>#<sub>`, with `sub_id` | the Identity Chaining draft leaves claims transcription undefined |
| §4.3 | The digest of the act carried in `nonce` | binds an authentication to one act |
| §5.1 | CIBA without the `openid` scope and without an ID Token | the authority is not an OpenID Provider; CIBA leaves this case open |
| §5.6 | Accepting authorization detail types the authority does not know | types belong to receivers; RFC 9396 §5 says to refuse them |
| §7.4 | Showing the act before the person signs in, and carrying the digest of what she saw and chose in the `nonce` of the sign-in | the usual consent screen comes after signing in and proves nothing about what was shown; this binds her authentication to one act |
| §7.4 | Telling the person, after she signs in and before the code, that an open identity claim is missing or not verified, and letting her continue without it or decline | the value is known only when the provider returns; she decides whether the resource gets her approval without it |
| §7.7 | The page where a person sees and withdraws what she approved, at the fixed address `<issuer>/oauth/approvals`, signed in with the rules of §4.3 | no standard has a page for the person, nor a metadata member that names one; FAPI Grant Management is an API for callers |
| §8.1 | An API key carries its identifier and a prefix that marks it | to find it without comparing with every other, and so that a secret scanner recognizes it; no standard says how an API key looks |
| §8.2 | Past the limit of failed attempts, 429 with `temporarily_unavailable` and `Retry-After` | RFC 6749 §2.3.1 asks for protection against brute force and does not say how it answers; RFC 6585 has the status |
| §8.3 | The gate: the authority, in front of a resource, exchanging a caller's API key for its token; and its pre-request at `<issuer>/oauth/gate?resource=` | no standard defines how a proxy asks before passing a request; this one is answered the way common proxies already ask |
| §7.5 | `act` (RFC 8693 §4.1) in a token issued from an authorization code | RFC 8693 defines `act` for token exchange; the caller that acts for the person is named as in §5.4, and receivers read it the same way |

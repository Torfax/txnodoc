# Delivery — working draft

**Status:** draft 1, 2026-12-23. A companion of [the profile](profile.md), whose terms, key words and
two general rules (errors, clocks) it uses. An authority of the profile MAY leave this document out.
**License of this text:** CC BY 4.0 ([LICENSE](LICENSE)).

A system on the internet wants something from a program on a private network. It cannot call the program: the program
has no public address. The program can call out. So the system leaves what it wants at an authority both can reach, and
the program picks it up there, does it, and answers.

A **delivery** is what one caller leaves for another at the authority of the one that receives it. The **sender**
leaves it; the **recipient** picks it up. The authority keeps it until the recipient answers or it expires. It does not
read it, and it does not archive it.

In the other direction nothing is needed: the program calls the system with a token, like any caller (§1.6 of the
profile).

**When to use it:** only when neither can call the other. If the program already calls the system, the system keeps what
it wants and answers with it. If the program listens on its network, use a [route](route.md).

```
sender                          authority                          recipient
  | PUT /deliveries/gate/<id>      |                                   |
  |------------------------------->|          POST /deliveries (wait)  |
  |                                |<----------------------------------|
  |                                |  the delivery                     |
  |                                |---------------------------------->|
  |                                |          POST /deliveries (answer)|
  |  201, status: done, answer     |<----------------------------------|
  |<-------------------------------|                                   |
```

## 1. Resources and access

| Who | Resource (RFC 8707) | Scope | Who gives it |
|---|---|---|---|
| Sender | `<issuer>/deliveries/<recipient>` | `delivery.send` | a grant, made by the owner of the authority |
| Recipient | `<issuer>/deliveries` | `delivery.receive` | nobody: every registered caller has it, for what is addressed to it |

- `<recipient>` is the recipient's `client_id`. In the resource indicator it is written as it is; in the path of a
  request it MUST be percent-encoded as one segment (RFC 3986 §2.1).
- The token is one of the profile's, asked for as in §1.6 of the profile, or with an API key (§8.2 of the profile). It
  is presented as RFC 6750 §2.1 says. Refusals carry the challenge of §2.4 of the profile.
- A sender MAY belong to another authority, which the owner approved (§3 of the profile). It is then named
  `<issuer>#<sub>`. A recipient is always registered at the authority that keeps its deliveries.
- A sender and a recipient act for themselves. A token that acts for a person MUST be refused with
  `insufficient_scope`.
- A token bound to a key (RFC 9449) MUST be refused with `invalid_token` when it is presented as a bearer token.
- The authority MUST check the sender's grant, not only its token, on every request, and again before handing a
  delivery to the recipient. A delivery whose sender lost its grant MUST NOT be handed over: it is deleted.

An authority that does this publishes `delivery_endpoint` in its metadata (§1.2 of the profile), with the value
`<issuer>/deliveries`, and the RFC 9728 document of each resource. It publishes that of a recipient whether or not the
recipient exists.

## 2. Leaving

```http
PUT /deliveries/gate/0197f1c0-5a3e-7c1b-9d55-0f3d2f6f8a11 HTTP/1.1
Host: authority.example
Authorization: Bearer <token>
Content-Type: application/json
Prefer: wait=20

{ "content": { "open": "north" }, "expires_in": 60 }
```

- The last segment is the **id**, a UUID (RFC 9562) the sender chooses. It names one delivery among those of its
  recipient, whoever left it.
- `content` is REQUIRED: any JSON value, up to 256 KiB. What it means is between the sender and the recipient.
- `expires_in` is REQUIRED: whole seconds, from 1 to 604800 (seven days). An instruction that arrives late can do
  harm, so the sender always says how late is too late.
- The first time, the answer is 201. **Repeating the request changes nothing** (RFC 9110 §9.3.4): with the same content,
  200 and the state of the delivery, with its first expiry. A sender that got no answer repeats the request as it was.
  An id already used by another sender, or with other content, is 409 `conflict`. Two contents are the same when their
  canonical forms are (RFC 8785).
- Numbers are those of RFC 7493 §2.2. One that needs more than the precision of a double goes as a string.
- A recipient that is not registered is 404 `not_found`.
- With 1000 deliveries waiting between the same two callers, 429 `too_many`, with `Retry-After`.

The answer to `PUT` and to `GET` is the state:

```json
{
  "id": "0197f1c0-5a3e-7c1b-9d55-0f3d2f6f8a11",
  "to": "gate",
  "status": "done",
  "left_at": "2026-12-23T15:04:05.000Z",
  "expires_at": "2026-12-23T15:05:05.000Z",
  "picked_up_at": "2026-12-23T15:04:05.120Z",
  "answered_at": "2026-12-23T15:04:05.480Z",
  "answer": { "opened": true }
}
```

| `status` | Meaning |
|---|---|
| `waiting` | not answered yet, whether or not it was picked up |
| `done`, `failed` | what the recipient answered |
| `expired` | it expired with no answer. If `picked_up_at` is null, it was not done. If it is not, **nobody knows**: the recipient had it |

- `GET` on the same address reads the state.
- `DELETE` withdraws a delivery nobody picked up, or forgets one that ended: 204. One that was picked up and not
  answered is 409 `picked_up`: it may be being done.
- A sender reads and deletes only what it left. Anything else is 404 `not_found`.

A sender SHOULD delete a delivery once it has read its end.

## 3. Picking up and answering

One request does both, as RFC 8936 §2 does: it answers what the recipient had, and brings what comes next.

```http
POST /deliveries HTTP/1.1
Host: authority.example
Authorization: Bearer <token>
Content-Type: application/json
Prefer: wait=20

{
  "answers": [{ "id": "0197f1c0-…", "status": "done", "content": { "opened": true } }],
  "max": 10,
  "lease_seconds": 60
}
```

```json
{
  "deliveries": [
    {
      "id": "0197f1c1-…",
      "from": "shop",
      "left_at": "2026-12-23T15:04:07.000Z",
      "expires_at": "2026-12-23T15:05:07.000Z",
      "attempt": 1,
      "content": { "open": "south" }
    }
  ],
  "more": false,
  "unknown": []
}
```

- Every member of the request is OPTIONAL; its body is a JSON object, `{}` at least.
- `answers`: up to 100. `status` is `done` or `failed`; `content` is any JSON value up to 256 KiB, or absent. The first
  answer to a delivery counts, and repeating one is harmless. If one is malformed, none is recorded.
- `max`: how many deliveries to bring, from 0 to 100; 10 if absent. With 0 the request only answers. An authority MAY
  bring fewer. `more` says that others are ready.
- `lease_seconds`: how long the recipient has to answer each one, from 5 to 3600; 60 if absent. While it runs, the
  delivery is offered to nobody else. When it ends with no answer, the delivery is offered again, with a higher
  `attempt`, until it expires.
- `unknown`: ids among the answers that were never offered to this recipient, or were already forgotten. There is
  nothing to do about them.
- An answer that arrives after the delivery expired MUST be accepted: it says what happened.
- Deliveries come in the order they became available: in the order they were left, and one offered again after those
  that were ready before it.

**A delivery arrives at least once, not exactly once.** A recipient that did something and stopped before answering
will be offered it again. It MUST be able to recognize an id it already did, and answer it without doing it again.

## 4. Waiting

`Prefer: wait=N` (RFC 7240 §4.3), on `PUT`, `GET` and `POST`, holds the request open up to N seconds: a sender until
its delivery ends, a recipient until there is something for it. The authority applies at most 30 and says what it
applied in `Preference-Applied`. When the time passes, the answer is the usual one, with what there is: `waiting`, or
no deliveries. That is not an error, and the next request goes on from there.

With it a recipient learns of a delivery at once without asking all the time, and a sender leaves something and reads
its answer in one request.

A delivery is not offered to a recipient whose connection the authority knows is closed. If it closes at the last
moment, the lease covers it.

## 5. What the authority keeps

| What | Until |
|---|---|
| the content of a delivery | it is answered, or it expires |
| the answer | the sender deletes the delivery, or seven days |
| the id, the dates and how it ended | the same: until then, a repeated request is recognized |

- An authority MUST NOT keep any of it longer, except for the time its cleaning takes, which SHOULD be minutes.
- What it keeps on disk —content, answer, and any digest of them— MUST be encrypted with a key that is not in the same
  file.
- It MUST NOT write contents or answers to a log, nor show them to whoever administers it.
- It records that a delivery was dropped because its sender lost its grant: the id and the two callers.

## 6. Errors

A JSON object with `error` and `error_description`, as in the profile.

| Status | `error` | When |
|---|---|---|
| 400 | `invalid_request` | the request is malformed (415 if it is not JSON, 405 with `Allow` for another method) |
| 401 | `invalid_token` | no token, or not one for this resource; or the recipient was withdrawn |
| 403 | `insufficient_scope` | the token lacks the scope, or the sender's grant was withdrawn |
| 404 | `not_found` | no such recipient, no such delivery, or no such address |
| 409 | `conflict` | the id was used for something else |
| 409 | `picked_up` | withdrawing what the recipient has |
| 413 | `too_large` | a content over 256 KiB, or a request over 1 MiB |
| 429 | `too_many` | too many waiting between the two; `Retry-After` says when to try again |

## 7. Evidence, and what this does not cover

`interop/entrega.mjs`, run on 2026-12-23: 20 of 20. The sender is a service of another
owner, with a key registered at its own authority, using plain HTTP requests. The recipient is a
program in Python with its standard library and an API key; it listens on nothing.
The test covers an answer in the same request, a repeated request, a recipient that stops before answering, one that is
switched off, a withdrawn grant, and what is left on the authority's disk.

What it does not show:

- **Both programs were written by the author of this text.** Nobody else has implemented either role from it.
- **The suite (§6 of the profile) does not check this document yet.**
- **No load was tested,** nor a recipient across a real private network with a proxy that cuts long requests. One that
  does calls for a shorter `wait`.

Not covered:

- a recipient that can only be called, and cannot call out: something next to it has to pick up and call it;
- leaving something for a person, one message for several recipients, a strict order, replacing an earlier message with
  a newer one (as `Topic` does in RFC 8030 §5.4);
- large files and high volume. A message broker does that, and can take the authority's tokens.

## 8. Where it comes from

No standard was found that does this whole, for any content, over HTTP, with the permission of the recipient's owner.
Each part follows one that exists:

| Part | From |
|---|---|
| picking up and answering in one request | RFC 8936 §2, whose content is only security events: RFC 8417 says they "are not commands" |
| expiry chosen by the sender, offering again what was not acknowledged | RFC 8030 §5.2 and §6.2, for browsers, with no answer back |
| an id chosen by the sender, and a repeat that is harmless | RFC 9110 §9.3.4 |
| waiting | RFC 7240 §4.3 |
| who may, and for which resource | the profile: RFC 6749, 6750, 8707, 9068, 9728 |

What this document declares, because no standard names it: the metadata member `delivery_endpoint`, the scopes
`delivery.send` and `delivery.receive`, the shape of the bodies, and the error codes `conflict`, `picked_up`,
`too_large`, `too_many` and `not_found`.

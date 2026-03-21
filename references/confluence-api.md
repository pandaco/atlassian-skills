# Confluence REST API Reference

Cloud: `Authorization: Basic base64(email:token)` — URL under `/wiki/`
Server/DC: `Authorization: Bearer PAT` — no `/wiki` prefix

> POST/PUT/DELETE → confirmation required (see SKILL.md).

Pagination: `?start=0&limit=25`. API v2 uses cursor-based pagination.

---

## 1 — Search

### CQL search
```
GET /wiki/rest/api/search?cql=type=page AND space.key="DEV" AND title~"architecture"&limit=20&expand=body.view
```
CQL examples: `text~"NestJS"` | `lastModified>="2024-01-01"` | `ancestor=12345678` | `label="architecture"` | `creator=currentUser()`

### User search
```
GET /wiki/rest/api/search/user?cql=user.fullname~"Name"&limit=10
```

---

## 2 — Pages

### Read page
```
GET /wiki/rest/api/content/{id}?expand=body.storage,version,space,ancestors
```
Expansions: `body.storage` (raw XHTML), `body.view` (rendered HTML, lighter), `version` (required before update), `ancestors`, `children.page`.

### List pages in space
```
GET /wiki/rest/api/content?spaceKey=DEV&type=page&limit=25&start=0&expand=version&orderby=modified+desc
```

### Child pages
```
GET /wiki/rest/api/content/{id}/child/page?limit=25&start=0&expand=version
```

### Version history
```
GET /wiki/rest/api/content/{id}/history
```

### List spaces
```
GET /wiki/rest/api/space?limit=50&expand=description.plain
```

---

## 3 — Create & Edit Pages

### Create page ⚠️
```
POST /wiki/rest/api/content
```
Body: `{"type":"page","title":"...","space":{"key":"DEV"},"ancestors":[{"id":"PARENT_ID"}],"body":{"storage":{"value":"<p>Content</p>","representation":"storage"}}}`

Omit `ancestors` for space root. Response includes `id` and `_links.webui`.

### Update page ⚠️
**Always GET first** for `version.number`, then increment by 1.
```
PUT /wiki/rest/api/content/{id}
```
Body: `{"id":"...","type":"page","title":"...","version":{"number":N+1},"body":{"storage":{"value":"<p>Full content</p>","representation":"storage"}}}`

Update replaces content entirely. To append: GET body.storage.value, concatenate, PUT.

### Move page ⚠️
Same as update — change `ancestors` field.

### Delete page ⚠️
```
DELETE /wiki/rest/api/content/{id}
```
Moves to trash (recoverable). 204 on success.

---

## 4 — Comments

```
GET  /wiki/rest/api/content/{id}/child/comment?expand=body.storage,version&limit=25
POST /wiki/rest/api/content/{id}/child/comment ⚠️
```
Body: `{"type":"comment","container":{"id":"{pageId}","type":"page"},"body":{"storage":{"value":"<p>Comment</p>","representation":"storage"}}}`

Reply: `POST /wiki/rest/api/content/{commentId}/child/comment ⚠️` — same body without `container`.

---

## 5 — Labels

```
GET    /wiki/rest/api/content/{id}/label
POST   /wiki/rest/api/content/{id}/label ⚠️            — Body: [{"prefix":"global","name":"tag"}]
DELETE /wiki/rest/api/content/{id}/label/{name} ⚠️
```

---

## 6 — Attachments

```
GET    /wiki/rest/api/content/{id}/child/attachment?expand=version&limit=25
DELETE /wiki/rest/api/content/{attachmentId} ⚠️          — Irreversible
```

Upload ⚠️ (multipart, use raw curl):
```bash
curl -sf -X POST -H "Authorization: $AUTH" -H "X-Atlassian-Token: no-check" \
  -F "file=@/path/to/file.pdf" "$URL/wiki/rest/api/content/{id}/child/attachment"
```

---

## API v2 equivalences

| v1 | v2 |
|---|---|
| `GET /wiki/rest/api/content/{id}` | `GET /wiki/api/v2/pages/{id}` |
| `GET /wiki/rest/api/content?spaceKey=` | `GET /wiki/api/v2/spaces/{id}/pages` |
| `GET /wiki/rest/api/space` | `GET /wiki/api/v2/spaces` |

---

## XHTML Storage Format

```html
<h2>Section</h2>
<p>Text. <strong>Bold.</strong> <em>Italic.</em> <code>Code.</code></p>
<ul><li>Item</li></ul>
<ac:structured-macro ac:name="code">
  <ac:parameter ac:name="language">typescript</ac:parameter>
  <ac:plain-text-body><![CDATA[const x = 42;]]></ac:plain-text-body>
</ac:structured-macro>
<table><tbody><tr><th>Col</th></tr><tr><td>Val</td></tr></tbody></table>
<ac:link><ri:page ri:content-title="Page" ri:space-key="DEV"/></ac:link>
<ac:structured-macro ac:name="info"><ac:rich-text-body><p>Info box.</p></ac:rich-text-body></ac:structured-macro>
```
Other macros: `warning`, `note`, `tip`.

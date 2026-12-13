# mob_pdf

A [Mob](https://hexdocs.pm/mob) plugin: the text of a PDF on Android, read with
the platform's own `PdfRenderer` and `PdfRenderer.Page.getTextContents()`. No
PDF library ships in the app.

That API needs Android 15 (API 35), or API 30 to 34 with SDK extension S 13
(`PdfRendererPreV`). Elsewhere, and on a host build, every call answers
`{:error, :unsupported}`.

```elixir
{:ok, %{"title" => nil, "pages" => pages}} = MobPdf.extract(path, progress: self())
# {:mob_pdf_progress, page, pages} arrives while it reads.
```

Errors: `:unsupported`, `:no_text` (scanned or image-only), `:locked`
(password), `:unreadable` (missing, not a PDF, damaged). The platform exposes
no document metadata, so `"title"` is always `nil`.

## Installation

```elixir
# mix.exs
{:mob_pdf, "~> 0.1"}

# mob.exs
config :mob, :plugins, [:mob_pdf]
```

The package is signed; record trust in its key once per host app:

```sh
mix deps.get
mix mob.plugin.trust mob_pdf
```

After editing anything under `priv/`, sign again with
`mix mob.plugin.sign --plugin ../mob_pdf` (key in `~/.mob/keys/mob_pdf.priv`).

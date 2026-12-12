defmodule MobPdf do
  @moduledoc """
  Text from PDF files on Android, with the platform's own `PdfRenderer` and
  `PdfRenderer.Page.getTextContents()`. That needs Android 15 (API 35), or
  API 30 to 34 with SDK extension S 13 (`PdfRendererPreV`). Elsewhere every
  call answers `{:error, :unsupported}`, as it does on a host build.

      {:ok, %{"title" => nil, "pages" => ["Page one text\\n...", ...]}} =
        MobPdf.extract("/data/user/0/app/cache/report.pdf", progress: self())

  Each page is its text in the order the PDF draws it, lines separated by
  `"\\n"`. `"title"` is always `nil`: the platform API exposes no document
  metadata.

  Errors: `:unsupported` (the Android version has no text API), `:no_text`
  (no page has text: a scanned or image-only PDF), `:locked` (it needs a
  password), `:unreadable` (missing, not a PDF, or damaged).

  The call blocks the calling process on a dirty I/O scheduler (never the
  Android main thread) until every page is read, so run it in a task. With
  `progress: pid`, `pid` receives `{:mob_pdf_progress, page, pages}` while it
  runs (at most every quarter second, and after the last page).
  """

  @type reason :: :unsupported | :no_text | :locked | :unreadable
  @type document :: %{String.t() => String.t() | nil | [String.t()]}

  @reasons %{
    "unsupported" => :unsupported,
    "no_text" => :no_text,
    "locked" => :locked,
    "unreadable" => :unreadable
  }

  @doc "True when the NIF is linked (on the phone). Says nothing of the Android version."
  @spec available?() :: boolean()
  def available?, do: :mob_pdf_nif.available()

  @doc """
  Every page's text from `source`: a file path, a `file://` URI or a
  `content://` URI the app can read. Option: `:progress`, a pid.
  """
  @spec extract(String.t(), keyword()) :: {:ok, document()} | {:error, reason()}
  def extract(source, opts \\ []) when is_binary(source) do
    if available?() do
      req = JSON.encode!(%{cmd: "extract", source: source})

      case :mob_pdf_nif.call(req, Keyword.get(opts, :progress, :undefined)) do
        {:ok, json} -> json |> JSON.decode!() |> reply()
        {:error, _jni} -> {:error, :unreadable}
      end
    else
      {:error, :unsupported}
    end
  end

  defp reply(%{"ok" => true, "pages" => pages} = reply),
    do: {:ok, %{"title" => reply["title"], "pages" => pages}}

  defp reply(%{"error" => error}), do: {:error, Map.get(@reasons, error, :unreadable)}
end

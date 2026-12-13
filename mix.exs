defmodule MobPdf.MixProject do
  use Mix.Project

  @source_url "https://github.com/GenericJam/mob_pdf"
  @version "0.1.0"

  def project do
    [
      app: :mob_pdf,
      version: @version,
      elixir: "~> 1.18",
      description: "PDF text extraction on Android with the platform's PdfRenderer.",
      source_url: @source_url,
      package: package(),
      docs: docs(),
      deps: deps()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp deps do
    [
      {:mob, "~> 0.9"},
      # mix mob.plugin.keygen / mob.plugin.sign / mob.validate_plugin.
      # Dev-only: never part of a host's dependency tree.
      {:mob_dev, "~> 0.7.40", only: :dev, runtime: false},
      # HexDocs, built by `mix hex.publish`.
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end

  # The release workflow tags the bare version ("0.1.0").
  defp docs do
    [
      main: "readme",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"],
      source_ref: @version,
      source_url: @source_url
    ]
  end

  # priv/ ships whole: the manifest, priv/mob_plugin.pub, priv/mob_plugin.sig
  # and every native source the host's build reads. The signature lists those
  # files, so a file left out of the package fails verification on every host.
  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files: ~w(lib priv src mix.exs README.md CHANGELOG.md LICENSE)
    ]
  end
end

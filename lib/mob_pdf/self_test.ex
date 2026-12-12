defmodule MobPdf.SelfTest do
  @moduledoc """
  The plugin's on-device proof (`Mob.Plugin.SelfTest`), run by
  `mix mob.selftest`. A pass means the NIF is linked and the Kotlin bridge
  answered: a missing file is `:unreadable`, or `:unsupported` on an Android
  without the text API.
  """
  @behaviour Mob.Plugin.SelfTest

  @impl true
  def run(%{platform: :android}) do
    case MobPdf.extract("/nonexistent/mob_pdf_selftest.pdf") do
      {:error, reason} when reason in [:unreadable, :unsupported] -> :pass
      other -> {:fail, "MobPdf.extract/2 returned #{inspect(other)}"}
    end
  end

  def run(%{platform: platform}), do: {:skip, "mob_pdf is Android only (#{platform})"}
end

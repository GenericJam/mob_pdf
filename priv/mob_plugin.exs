%{
  name: :mob_pdf,
  mob_version: "~> 0.9",
  plugin_spec_version: 1,
  description:
    "PDF text extraction with Android's PdfRenderer (getTextContents, Android 15 or " <>
      "SDK extension S 13)",
  nifs: [
    # :module is the C/Erlang NIF name (a valid C token), NOT an Elixir
    # module: ERL_NIF_INIT uses it as both the registered module name and the
    # static-init C symbol prefix.
    %{module: :mob_pdf_nif, native_dir: "priv/native/jni", lang: :c, platform: :android}
  ],
  android: %{
    bridge_kt: ["priv/native/android/MobPdfBridge.kt"],
    bridge_class: "io.mob.pdf.MobPdfBridge"
  },
  # On-device proof, run by `mix mob.selftest` (see Mob.Plugin.SelfTest).
  selftest: MobPdf.SelfTest
}

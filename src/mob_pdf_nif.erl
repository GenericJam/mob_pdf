%% mob_pdf_nif: Erlang stub for the C NIF in priv/native/jni/mob_pdf_nif.c.
%%
%% On device the NIF is statically linked into the host binary. On a host dev
%% build it isn't, so on_load tolerates the failure (the module stays loadable)
%% and call/2 falls back to nif_error, while available/0 answers false.
-module(mob_pdf_nif).
-export([available/0, call/2]).
-on_load(init/0).

init() ->
    case erlang:load_nif("mob_pdf_nif", 0) of
        ok -> ok;
        {error, _} -> ok
    end.

available() -> false.

call(_Json, _ProgressPid) -> erlang:nif_error(nif_not_loaded).

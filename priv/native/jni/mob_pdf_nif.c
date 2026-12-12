/*
 * mob_pdf_nif.c (Android): MobPdf's NIF over the Kotlin bridge
 * io.mob.pdf.MobPdfBridge (priv/native/android).
 *
 * The bridge takes one JSON command and answers one JSON reply:
 *
 *   available()               -> true
 *   call(JsonBin, Progress)   -> {ok, JsonBin} | {error, {jni, Reason}}
 *
 * Progress is a local pid or any other term for none. While call/2 runs, the
 * bridge reports pages through nativeProgress(token, page, pages), which sends
 * {mob_pdf_progress, Page, Pages} to that pid. The token points at a struct on
 * this NIF's stack, and nativeProgress only runs inside callBridge on this
 * same thread, so the struct outlives every use of it.
 *
 * Reason: no_jenv | bridge_not_registered | too_large | alloc | call_failed.
 *
 * nativeRegister runs from MobPluginBootstrap.registerAll (MainActivity.onCreate)
 * before the BEAM starts, while the app class loader is on the stack. call/2 is
 * a dirty I/O NIF: reading a long PDF takes seconds.
 */

#include <erl_nif.h>
#include <jni.h>
#include <stdint.h>

/* mob core exports, linked into the same .so. */
extern JNIEnv *get_jenv(int *attached);
extern JavaVM *g_jvm;

static jclass g_cls = NULL;
static jmethodID g_call = NULL;

typedef struct {
    ErlNifEnv *caller;
    ErlNifPid pid;
} progress_target;

JNIEXPORT void JNICALL
Java_io_mob_pdf_MobPdfBridge_nativeRegister(JNIEnv *jenv, jclass cls) {
    if (g_cls != NULL)
        return;
    jmethodID call = (*jenv)->GetStaticMethodID(jenv, cls, "callBridge", "([BJ)[B");
    if ((*jenv)->ExceptionCheck(jenv)) {
        (*jenv)->ExceptionClear(jenv);
        return;
    }
    g_call = call;
    g_cls = (jclass)(*jenv)->NewGlobalRef(jenv, cls);
}

/* Called by the bridge on the NIF's own (dirty scheduler) thread, inside
 * callBridge, so the send passes the NIF's env as the caller env. */
JNIEXPORT void JNICALL
Java_io_mob_pdf_MobPdfBridge_nativeProgress(JNIEnv *jenv, jclass cls, jlong token, jint page,
                                            jint pages) {
    (void)jenv;
    (void)cls;
    progress_target *target = (progress_target *)(intptr_t)token;
    if (target == NULL)
        return;
    ErlNifEnv *env = enif_alloc_env();
    if (env == NULL)
        return;
    ERL_NIF_TERM msg = enif_make_tuple3(env, enif_make_atom(env, "mob_pdf_progress"),
                                        enif_make_int(env, page), enif_make_int(env, pages));
    enif_send(target->caller, &target->pid, env, msg);
    enif_free_env(env);
}

static ERL_NIF_TERM mk_jni_error(ErlNifEnv *env, const char *reason) {
    return enif_make_tuple2(
        env, enif_make_atom(env, "error"),
        enif_make_tuple2(env, enif_make_atom(env, "jni"), enif_make_atom(env, reason)));
}

static ERL_NIF_TERM mk_available(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;
    (void)argv;
    return enif_make_atom(env, "true");
}

static ERL_NIF_TERM mk_call(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;
    ErlNifBinary req;
    if (!enif_inspect_binary(env, argv[0], &req))
        return enif_make_badarg(env);
    if (req.size > (size_t)INT32_MAX)
        return mk_jni_error(env, "too_large");
    if (g_cls == NULL)
        return mk_jni_error(env, "bridge_not_registered");

    progress_target target;
    jlong token = 0;
    if (enif_get_local_pid(env, argv[1], &target.pid)) {
        target.caller = env;
        token = (jlong)(intptr_t)&target;
    }

    int attached = 0;
    JNIEnv *jenv = get_jenv(&attached);
    if (!jenv)
        return mk_jni_error(env, "no_jenv");

    ERL_NIF_TERM result;
    jbyteArray jreq = (*jenv)->NewByteArray(jenv, (jsize)req.size);
    if (jreq == NULL || (*jenv)->ExceptionCheck(jenv)) {
        (*jenv)->ExceptionClear(jenv);
        result = mk_jni_error(env, "alloc");
        goto done;
    }
    (*jenv)->SetByteArrayRegion(jenv, jreq, 0, (jsize)req.size, (const jbyte *)req.data);

    jbyteArray ret =
        (jbyteArray)(*jenv)->CallStaticObjectMethod(jenv, g_cls, g_call, jreq, token);
    (*jenv)->DeleteLocalRef(jenv, jreq);
    if ((*jenv)->ExceptionCheck(jenv) || ret == NULL) {
        (*jenv)->ExceptionClear(jenv);
        result = mk_jni_error(env, "call_failed");
        goto done;
    }

    jsize len = (*jenv)->GetArrayLength(jenv, ret);
    ErlNifBinary bin;
    if (!enif_alloc_binary((size_t)len, &bin)) {
        (*jenv)->DeleteLocalRef(jenv, ret);
        result = mk_jni_error(env, "alloc");
        goto done;
    }
    (*jenv)->GetByteArrayRegion(jenv, ret, 0, len, (jbyte *)bin.data);
    (*jenv)->DeleteLocalRef(jenv, ret);
    result = enif_make_tuple2(env, enif_make_atom(env, "ok"), enif_make_binary(env, &bin));

done:
    if (attached)
        (*g_jvm)->DetachCurrentThread(g_jvm);
    return result;
}

static ErlNifFunc nif_funcs[] = {
    {"available", 0, mk_available, 0},
    {"call", 2, mk_call, ERL_NIF_DIRTY_JOB_IO_BOUND},
};

ERL_NIF_INIT(mob_pdf_nif, nif_funcs, NULL, NULL, NULL, NULL)

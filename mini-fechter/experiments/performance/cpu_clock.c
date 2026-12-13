// Linux, Godot 4.7. Loaded only by the optional profiling scene.
#define _POSIX_C_SOURCE 200809L
#include <time.h>
#include "gdextension_interface.h"

static GDExtensionInterfaceGetProcAddress api;
static GDExtensionClassLibraryPtr library;
static GDExtensionVariantFromTypeConstructorFunc make_int;
static GDExtensionPtrDestructor drop_name;
static void *class_name;
static const clockid_t clocks[] = {CLOCK_THREAD_CPUTIME_ID, CLOCK_PROCESS_CPUTIME_ID};

static int64_t now_ns(const void *which) {
    struct timespec time;
    if (clock_gettime(*(const clockid_t *)which, &time) != 0) return -1;
    return time.tv_sec * INT64_C(1000000000) + time.tv_nsec;
}

static void read_clock(void *which, GDExtensionClassInstancePtr instance,
                       const GDExtensionConstVariantPtr *args, GDExtensionInt count,
                       GDExtensionVariantPtr out, GDExtensionCallError *error) {
    (void)instance;
    (void)args;
    error->error = count ? GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS : GDEXTENSION_CALL_OK;
    int64_t value = now_ns(which);
    make_int(out, &value);
}

static void read_ptr(void *which, GDExtensionClassInstancePtr instance,
                     const GDExtensionConstTypePtr *args, GDExtensionTypePtr out) {
    (void)instance;
    (void)args;
    *(int64_t *)out = now_ns(which);
}

// The class is abstract, has no per-instance state and exposes only static methods.
static void free_instance(void *unused, GDExtensionClassInstancePtr instance) {
    (void)unused;
    (void)instance;
}

static void register_clocks(void *unused, GDExtensionInitializationLevel level) {
    (void)unused;
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    GDExtensionInterfaceStringNameNewWithLatin1Chars name =
        (GDExtensionInterfaceStringNameNewWithLatin1Chars)api("string_name_new_with_latin1_chars");
    GDExtensionInterfaceStringNewWithLatin1Chars string =
        (GDExtensionInterfaceStringNewWithLatin1Chars)api("string_new_with_latin1_chars");
    GDExtensionInterfaceVariantGetPtrDestructor destructor =
        (GDExtensionInterfaceVariantGetPtrDestructor)(void (*)(void))api("variant_get_ptr_destructor");
    drop_name = destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    make_int = ((GDExtensionInterfaceGetVariantFromTypeConstructor)(void (*)(void))
        api("get_variant_from_type_constructor"))(GDEXTENSION_VARIANT_TYPE_INT);
    void *parent, *empty, *hint;
    name(&class_name, "PlanningCpuClock", 0);
    name(&parent, "Object", 0);
    name(&empty, "", 0);
    string(&hint, "");
    GDExtensionClassCreationInfo6 info = {
        .is_abstract = 1, .is_exposed = 1, .free_instance_func = free_instance
    };
    ((GDExtensionInterfaceClassdbRegisterExtensionClass6)
        api("classdb_register_extension_class6"))(library, &class_name, &parent, &info);
    GDExtensionPropertyInfo result = {
        .type = GDEXTENSION_VARIANT_TYPE_INT, .name = &empty,
        .class_name = &empty, .hint_string = &hint
    };
    for (int i = 0; i < 2; ++i) {
        void *method;
        name(&method, i ? "process_ns" : "thread_ns", 0);
        GDExtensionClassMethodInfo signature = {
            .name = &method, .method_userdata = (void *)&clocks[i],
            .call_func = read_clock, .ptrcall_func = read_ptr,
            .method_flags = GDEXTENSION_METHOD_FLAG_NORMAL | GDEXTENSION_METHOD_FLAG_STATIC,
            .has_return_value = 1, .return_value_info = &result,
            .return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_INT_IS_INT64
        };
        ((GDExtensionInterfaceClassdbRegisterExtensionClassMethod)
            api("classdb_register_extension_class_method"))(library, &class_name, &signature);
        drop_name(&method);
    }
    destructor(GDEXTENSION_VARIANT_TYPE_STRING)(&hint);
    drop_name(&empty);
    drop_name(&parent);
}

static void unregister_clocks(void *unused, GDExtensionInitializationLevel level) {
    (void)unused;
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    ((GDExtensionInterfaceClassdbUnregisterExtensionClass)
        api("classdb_unregister_extension_class"))(library, &class_name);
    drop_name(&class_name);
}

GDExtensionBool planning_clock_init(GDExtensionInterfaceGetProcAddress get_proc,
                                    GDExtensionClassLibraryPtr lib,
                                    GDExtensionInitialization *init) {
    if (!get_proc("classdb_register_extension_class6")) return 0;
    api = get_proc;
    library = lib;
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->initialize = register_clocks;
    init->deinitialize = unregister_clocks;
    return 1;
}

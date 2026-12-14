// il2cpp_api.c —— dlsym 解析 il2cpp 导出函数
#include "il2cpp_api.h"
#include <dlfcn.h>
#include <string.h>

#define RESOLVE(field, name)                                       \
    do {                                                           \
        *(void**)(&out->field) = dlsym(unity_handle, name);        \
        if (!out->field) return __LINE__;                          \
    } while (0)

int h2_il2cpp_load(void* unity_handle, H2Il2Cpp* out) {
    memset(out, 0, sizeof(*out));
    RESOLVE(domain_get, "il2cpp_domain_get");
    RESOLVE(domain_assembly_open, "il2cpp_domain_assembly_open");
    RESOLVE(assembly_get_image, "il2cpp_assembly_get_image");
    RESOLVE(class_from_name, "il2cpp_class_from_name");
    RESOLVE(class_get_method_from_name, "il2cpp_class_get_method_from_name");
    RESOLVE(class_get_field_from_name, "il2cpp_class_get_field_from_name");
    RESOLVE(field_get_offset, "il2cpp_field_get_offset");
    RESOLVE(field_get_value, "il2cpp_field_get_value");
    RESOLVE(field_set_value, "il2cpp_field_set_value");
    RESOLVE(runtime_invoke, "il2cpp_runtime_invoke");
    RESOLVE(string_new, "il2cpp_string_new");
    RESOLVE(class_get_type, "il2cpp_class_get_type");
    RESOLVE(type_get_object, "il2cpp_type_get_object");
    RESOLVE(array_length, "il2cpp_array_length");
    RESOLVE(thread_attach, "il2cpp_thread_attach");
    RESOLVE(thread_detach, "il2cpp_thread_detach");
    RESOLVE(object_unbox, "il2cpp_object_unbox");
    RESOLVE(object_get_class, "il2cpp_object_get_class");
    RESOLVE(string_length, "il2cpp_string_length");
    RESOLVE(string_chars, "il2cpp_string_chars");
    return 0;
}

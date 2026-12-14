// il2cpp_api.h —— 运行时 dlsym 加载 il2cpp 导出 API（UnityFramework 已确认导出全部下列符号）
#pragma once
#include <stdint.h>
#include <stddef.h>

typedef struct Il2CppDomain Il2CppDomain;
typedef struct Il2CppAssembly Il2CppAssembly;
typedef struct Il2CppImage Il2CppImage;
typedef struct Il2CppClass Il2CppClass;
typedef struct MethodInfo MethodInfo;
typedef struct FieldInfo FieldInfo;
typedef struct Il2CppType Il2CppType;
typedef struct Il2CppException Il2CppException;

typedef struct Il2CppObject { void* klass; void* monitor; } Il2CppObject;

typedef struct Il2CppString {
    Il2CppObject obj;
    int32_t length;
    uint16_t chars[1];
} Il2CppString;

typedef struct Il2CppArray {
    Il2CppObject obj;
    void* bounds;
    uintptr_t max_length;
} Il2CppArray;

typedef struct H2Il2Cpp {
    Il2CppDomain* (*domain_get)(void);
    const Il2CppAssembly* (*domain_assembly_open)(Il2CppDomain*, const char*);
    const Il2CppImage* (*assembly_get_image)(const Il2CppAssembly*);
    Il2CppClass* (*class_from_name)(const Il2CppImage*, const char*, const char*);
    MethodInfo* (*class_get_method_from_name)(Il2CppClass*, const char*, int);
    FieldInfo* (*class_get_field_from_name)(Il2CppClass*, const char*);
    size_t (*field_get_offset)(FieldInfo*);
    void (*field_get_value)(void*, FieldInfo*, void*);
    void (*field_set_value)(void*, FieldInfo*, void*);
    Il2CppObject* (*runtime_invoke)(const MethodInfo*, void*, void**, Il2CppException**);
    Il2CppString* (*string_new)(const char*);
    Il2CppType* (*class_get_type)(Il2CppClass*);
    Il2CppObject* (*type_get_object)(const Il2CppType*);
    int (*array_length)(const Il2CppArray*);
    void* (*thread_attach)(Il2CppDomain*);
    void (*thread_detach)(void*);
    void* (*object_unbox)(Il2CppObject*);
    Il2CppClass* (*object_get_class)(void*);
    uint32_t (*string_length)(Il2CppString*);
    uint16_t* (*string_chars)(Il2CppString*);
} H2Il2Cpp;

// 从已加载的 UnityFramework 句柄里解析所有符号；成功返回 0
int h2_il2cpp_load(void* unity_handle, H2Il2Cpp* out);

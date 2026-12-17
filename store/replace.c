// moonbitlang/x/fs 缺少原子替换操作。
#include <stdio.h>
#include <moonbit.h>
#if defined(_WIN32)
#include <windows.h>
#endif

MOONBIT_FFI_EXPORT int32_t calendar_replace(moonbit_bytes_t src, moonbit_bytes_t dst) {
#if defined(_WIN32)
    return MoveFileExW((LPCWSTR)src, (LPCWSTR)dst,
                       MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) ? 0 : -1;
#else
    return rename((const char *)src, (const char *)dst);
#endif
}

MOONBIT_FFI_EXPORT int32_t calendar_config_platform(void) {
#if defined(_WIN32)
    return 1;
#elif defined(__APPLE__)
    return 2;
#else
    return 0;
#endif
}

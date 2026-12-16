#include <wchar.h>
// Python.h를 포함하면 프레임워크 모듈맵과 충돌하므로 필요한 C API만 직접 선언한다.
typedef int PyGILState_STATE;
typedef struct _ts PyThreadState;
wchar_t *Py_DecodeLocale(const char *arg, size_t *size);
void Py_SetPythonHome(const wchar_t *home);
void Py_InitializeEx(int initsigs);
int Py_IsInitialized(void);
int PyRun_SimpleString(const char *command);
PyThreadState *PyEval_SaveThread(void);
PyGILState_STATE PyGILState_Ensure(void);
void PyGILState_Release(PyGILState_STATE);
// MP3 인코더(LAME): Support/lame/include
#include "lame.h"

import Foundation

/// 앱 프로세스 안에서 Python을 한 번만 초기화하고 runner.run()을 호출한다.
enum PythonBridge {
    private static var started = false
    private static let lock = NSLock()

    static func start() throws {
        lock.lock(); defer { lock.unlock() }
        if started { return }
        let res = Bundle.main.resourcePath!
        // iOS의 Python에는 CA 인증서가 없으므로 번들에 넣은 Mozilla CA 목록을 쓴다
        setenv("SSL_CERT_FILE", "\(res)/app/cacert.pem", 1)
        setenv("REQUESTS_CA_BUNDLE", "\(res)/app/cacert.pem", 1)
        setenv("PYTHONDONTWRITEBYTECODE", "1", 1)
        setenv("PYTHONUNBUFFERED", "1", 1)
        let py = "\(res)/python"
        guard let home = Py_DecodeLocale(py, nil) else {
            throw NSError(domain: "Python", code: 1, userInfo: [NSLocalizedDescriptionKey: "Python 경로 변환 실패"])
        }
        Py_SetPythonHome(home)
        Py_InitializeEx(0)
        guard Py_IsInitialized() != 0 else {
            throw NSError(domain: "Python", code: 2, userInfo: [NSLocalizedDescriptionKey: "Python 초기화 실패"])
        }

        // sys.path: 표준 라이브러리와 앱 번들의 python 폴더(runner.py, yt_dlp)
        let setup = """
        import sys, os
        sys.stderr = sys.stdout = open(os.path.join(os.environ.get("TMPDIR", "/tmp"), "py-stderr.log"), "w", buffering=1)
        for p in ["\(res)/python/lib/python3.13", "\(res)/python/lib/python3.13/lib-dynload", "\(res)/app_packages", "\(res)/app"]:
            if p not in sys.path: sys.path.append(p)
        """
        PyRun_SimpleString(setup)
        PyEval_SaveThread()  // 메인 스레드의 GIL을 놓아 다른 스레드에서 호출할 수 있게 함
        started = true
    }

    static func run(url: String, outDir: String, logPath: String) -> Int32 {
        let gil = PyGILState_Ensure()
        defer { PyGILState_Release(gil) }
        func lit(_ s: String) -> String {
            let d = try! JSONSerialization.data(withJSONObject: [s], options: [.withoutEscapingSlashes])
            let j = String(data: d, encoding: .utf8)!
            return String(j.dropFirst().dropLast())  // JSON 문자열은 Python 문자열 리터럴로도 유효
        }
        let code = "import runner; runner.run(\(lit(url)), \(lit(outDir)), \(lit(logPath)))"
        return PyRun_SimpleString(code)
    }
}

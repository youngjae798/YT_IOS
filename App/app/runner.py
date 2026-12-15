"""앱 안에서 yt-dlp를 직접 실행한다(서브프로세스 없음). 진행 상황은 줄 단위 JSON으로 로그 파일에 쓴다.

ffmpeg가 없으므로 합치기는 하지 않는다. 영상 전용·음성 전용 파일을 따로 받고,
영상 하나가 끝날 때마다 두 파일의 경로를 `item` 이벤트로 앱(Swift)에 넘기면
AVFoundation이 하나의 MP4로 합친다. 재생목록이면 이것을 영상마다 반복한다.
중지는 `<로그경로>.cancel` 파일이 생기면 감지한다.
"""
import json, os, traceback


def run(url, out_dir, log_path):
    cancel_path = log_path + ".cancel"
    if os.path.exists(cancel_path):
        os.remove(cancel_path)
    log = open(log_path, "w", encoding="utf-8", buffering=1)
    errors = []
    state = {"done_files": 0, "i": 0, "n": 1}

    def emit(kind, **kw):
        log.write(json.dumps({"k": kind, **kw}, ensure_ascii=False) + "\n")

    def cancelled():
        return os.path.exists(cancel_path)

    class Logger:
        def debug(self, m): emit("log", m=m)
        def info(self, m): emit("log", m=m)
        def warning(self, m): emit("log", m="WARNING: " + m)
        def error(self, m):
            m = m if m.startswith("ERROR") else "ERROR: " + m
            errors.append(m)
            emit("log", m=m)

    def hook(d):
        import yt_dlp.utils as u
        if cancelled():
            raise u.DownloadCancelled("중지됨")
        # 영상 하나당 파일 2개(영상·음성). 전체 진행률 = (끝난 영상 수 + 현재 영상 진행) / 전체 영상 수
        if d["status"] == "downloading":
            total = d.get("total_bytes") or d.get("total_bytes_estimate") or 0
            frac = (d["downloaded_bytes"] / total) if total else 0
            item = (state["done_files"] + frac) / 2
            emit("progress", p=(state["i"] + min(item, 1.0)) / state["n"], i=state["i"] + 1, n=state["n"],
                 speed=d.get("_speed_str", ""), eta=d.get("_eta_str", ""))
        elif d["status"] == "finished":
            state["done_files"] += 1

    # AVFoundation이 합칠 수 있는 H.264(avc1) 영상 + AAC(m4a) 음성을 우선한다.
    fmt = "bv*[ext=mp4][vcodec^=avc1]+ba[ext=m4a]/b[ext=mp4]/b"
    opts = {
        "format": fmt,
        # watch?v=...&list=... 는 그 영상 하나만, /playlist?list=... 는 목록 전체를 받는다.
        "noplaylist": True,
        "outtmpl": os.path.join(out_dir, "%(title)s.%(ext)s"),
        "logger": Logger(),
        "progress_hooks": [hook],
        "restrictfilenames": False,
        "updatetime": False,
        "cachedir": False,
        # ffmpeg가 없어 "합칠 수 없음" 오류가 나는 것을 경고로 낮추고 파일은 따로 받는다.
        # 실제 오류는 Logger.error에 모아 두었다가 영상마다 판단한다.
        "ignoreerrors": True,
    }

    def real_error():
        real = [e for e in errors if "ffmpeg" not in e]
        return real[-1] if real else None

    def collect(info):
        """다운로드 결과에서 받은 파일 경로를 꺼낸다. 실패하면 RuntimeError."""
        if info is None or not info.get("requested_downloads"):
            raise RuntimeError(real_error() or "다운로드에 실패했습니다")
        rd = info["requested_downloads"][0]
        paths = [f["filepath"] for f in rd.get("requested_formats") or [] if f.get("filepath")]
        if not paths:
            paths = [rd["filepath"]]
        missing = [p for p in paths if not os.path.exists(p)]
        if missing:
            raise RuntimeError(real_error() or "받은 파일을 찾을 수 없습니다: " + missing[0])
        return paths

    try:
        import yt_dlp
        import yt_dlp.utils as u
        failed = 0
        was_cancelled = False
        with yt_dlp.YoutubeDL(opts) as ydl:
            # 1) 목록만 읽는다(process=False). 영상 한 개면 이 결과를 그대로 받는 데 쓴다.
            head = ydl.extract_info(url, download=False, process=False)
            if head is None:
                raise RuntimeError(real_error() or "주소를 읽을 수 없습니다")
            if head.get("entries") is not None and head.get("_type") in ("playlist", "multi_video"):
                entries = [e for e in head["entries"] if e]
                jobs = [("url", e.get("url") or e.get("webpage_url")) for e in entries]
                jobs = [j for j in jobs if j[1]]
                emit("playlist", title=head.get("title") or "", n=len(jobs))
            else:
                jobs = [("info", head)]
            state["n"] = max(len(jobs), 1)

            # 2) 영상마다 받고, 끝나면 바로 앱에 알려 합치기·저장을 시작하게 한다.
            for idx, (kind, ref) in enumerate(jobs):
                if cancelled():
                    was_cancelled = True
                    break
                state["i"], state["done_files"] = idx, 0
                errors.clear()
                try:
                    info = ydl.process_ie_result(ref, download=True) if kind == "info" else ydl.extract_info(ref, download=True)
                    paths = collect(info)
                    emit("item", i=idx + 1, n=len(jobs), title=(info or {}).get("title", ""), paths=paths)
                except u.DownloadCancelled:
                    was_cancelled = True
                    break
                except RuntimeError as e:
                    failed += 1
                    emit("item_fail", i=idx + 1, n=len(jobs), m=str(e))
                except Exception:
                    failed += 1
                    emit("item_fail", i=idx + 1, n=len(jobs), m=traceback.format_exc())
        emit("done", n=len(jobs), failed=failed, cancelled=was_cancelled)
    except BaseException as e:
        emit("error", m=(str(e) if isinstance(e, RuntimeError) else traceback.format_exc()))
    finally:
        log.close()

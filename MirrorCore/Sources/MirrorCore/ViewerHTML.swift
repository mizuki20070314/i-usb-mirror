import Foundation

public enum ViewerHTML {
    public static let page: String = #"""
<!doctype html>
<html lang="ja">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>USB Mirror - iPhone画面ミラー</title>
  <style>
    :root {
      color-scheme: dark;
      --bg: #111418;
      --panel: #1c2128;
      --panel2: #232a33;
      --text: #e6edf3;
      --muted: #9aa7b4;
      --accent: #4da3ff;
      --ok: #3fb950;
      --warn: #d29922;
      --err: #f85149;
      --border: #30363d;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "Hiragino Sans", "Noto Sans JP", sans-serif;
      background: var(--bg);
      color: var(--text);
      min-height: 100vh;
      display: flex;
      flex-direction: column;
    }
    header {
      padding: 12px 16px;
      background: var(--panel);
      border-bottom: 1px solid var(--border);
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      gap: 12px 16px;
    }
    h1 {
      margin: 0;
      font-size: 18px;
      font-weight: 600;
      white-space: nowrap;
    }
    .host-box {
      display: none;
      align-items: center;
      gap: 8px;
      flex-wrap: wrap;
    }
    .host-box.visible { display: flex; }
    .host-box label { color: var(--muted); font-size: 13px; }
    .host-box input {
      background: #0d1117;
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 6px 10px;
      font-size: 14px;
      width: 220px;
      max-width: 100%;
    }
    .btn {
      background: var(--panel2);
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 7px 12px;
      font-size: 13px;
      cursor: pointer;
      white-space: nowrap;
    }
    .btn:hover { border-color: #6e7681; background: #2b3440; }
    .btn:active { transform: translateY(1px); }
    .toolbar {
      padding: 10px 16px;
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      align-items: center;
      background: #161b22;
      border-bottom: 1px solid var(--border);
    }
    .spacer { flex: 1; }
    .status {
      font-size: 13px;
      color: var(--muted);
      display: flex;
      flex-wrap: wrap;
      gap: 6px 14px;
      align-items: center;
    }
    .status .dot {
      width: 9px;
      height: 9px;
      border-radius: 50%;
      background: var(--warn);
      display: inline-block;
      margin-right: 4px;
      vertical-align: middle;
    }
    .status .dot.ok { background: var(--ok); }
    .status .dot.err { background: var(--err); }
    main {
      flex: 1;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 16px;
      overflow: auto;
      min-height: 0;
    }
    .viewer {
      width: 100%;
      height: 100%;
      min-height: 60vh;
      display: flex;
      align-items: center;
      justify-content: center;
      position: relative;
    }
    .frame-wrap {
      max-width: 100%;
      max-height: calc(100vh - 170px);
      display: flex;
      align-items: center;
      justify-content: center;
      transform-origin: center center;
    }
    .frame-wrap.actual {
      max-width: none;
      max-height: none;
    }
    #stream {
      display: block;
      max-width: 100%;
      max-height: calc(100vh - 170px);
      width: auto;
      height: auto;
      border-radius: 8px;
      background: #000;
      box-shadow: 0 4px 24px rgba(0,0,0,0.4);
    }
    .frame-wrap.actual #stream {
      max-width: none;
      max-height: none;
    }
    .placeholder {
      position: absolute;
      color: var(--muted);
      text-align: center;
      padding: 24px;
      line-height: 1.7;
      font-size: 14px;
      pointer-events: none;
    }
    .placeholder.hidden { display: none; }
    footer {
      padding: 8px 16px;
      font-size: 12px;
      color: #7d8590;
      border-top: 1px solid var(--border);
      background: var(--panel);
      text-align: center;
    }
    code { color: #c9d1d9; }
    @media (max-width: 700px) {
      .toolbar { gap: 6px; }
      .btn { padding: 7px 10px; font-size: 12px; }
      #stream { max-height: calc(100vh - 220px); }
      .frame-wrap { max-height: calc(100vh - 220px); }
    }
  </style>
</head>
<body>
  <header>
    <h1>📱 USB Mirror</h1>
    <div class="host-box" id="hostBox">
      <label for="hostInput">接続先:</label>
      <input id="hostInput" type="text" placeholder="172.20.10.1:8080" spellcheck="false" autocomplete="off">
      <button class="btn" id="applyHostBtn">接続</button>
    </div>
  </header>

  <div class="toolbar">
    <button class="btn" id="fullscreenBtn" title="全画面表示">⛶ 全画面</button>
    <button class="btn" id="rotateBtn" title="90度回転">⟳ 回転</button>
    <button class="btn" id="fitBtn" title="表示サイズ切替">⇔ フィット/実寸</button>
    <button class="btn" id="snapshotBtn" title="スナップショットを保存">📷 保存</button>
    <span class="spacer"></span>
    <div class="status">
      <span><span class="dot" id="connDot"></span><span id="connText">接続待ち</span></span>
      <span>解像度: <span id="resText">-</span></span>
      <span>FPS: <span id="fpsText">-</span></span>
      <span>フレーム: <span id="frameText">-</span></span>
    </div>
  </div>

  <main id="mainArea">
    <div class="viewer">
      <div class="frame-wrap" id="frameWrap">
        <img id="stream" alt="iPhone screen stream">
      </div>
      <div class="placeholder" id="placeholder">
        画面を待っています…<br>
        iPhone側で配信を開始し、接続先が正しいか確認してください。
      </div>
    </div>
  </main>

  <footer>
    iPhoneの「インターネット共有」をUSBでONにして配信を開始 → このページで表示されます。
  </footer>

  <script>
    (function () {
      const DEFAULT_HOST = '172.20.10.1:8080';
      const params = new URLSearchParams(location.search);
      const paramHost = params.get('host');
      const isFile = location.protocol === 'file:';
      const needHostInput = isFile || !!paramHost;

      let host = paramHost || (isFile ? DEFAULT_HOST : location.host);
      let baseUrl = isFile || paramHost ? ('http://' + host) : '';
      let rotation = 0;
      let fitMode = true;
      let reconnectTimer = null;
      let lastFrameCount = null;
      let lastFrameTime = null;

      const hostBox = document.getElementById('hostBox');
      const hostInput = document.getElementById('hostInput');
      const applyHostBtn = document.getElementById('applyHostBtn');
      const streamImg = document.getElementById('stream');
      const frameWrap = document.getElementById('frameWrap');
      const placeholder = document.getElementById('placeholder');
      const connDot = document.getElementById('connDot');
      const connText = document.getElementById('connText');
      const resText = document.getElementById('resText');
      const fpsText = document.getElementById('fpsText');
      const frameText = document.getElementById('frameText');
      const fullscreenBtn = document.getElementById('fullscreenBtn');
      const rotateBtn = document.getElementById('rotateBtn');
      const fitBtn = document.getElementById('fitBtn');
      const snapshotBtn = document.getElementById('snapshotBtn');
      const mainArea = document.getElementById('mainArea');

      function setConnection(state, text) {
        connDot.className = 'dot ' + (state || '');
        connText.textContent = text;
      }

      function normalizeHost(value) {
        return value.trim().replace(/^https?:\/\//, '').replace(/\/+$/, '');
      }

      function applyHost(newHost) {
        host = normalizeHost(newHost) || DEFAULT_HOST;
        hostInput.value = host;
        baseUrl = (isFile || paramHost || !location.host) ? ('http://' + host) : '';
        // If served from the device itself (not file/param), keep same-origin.
        if (!isFile && !paramHost && location.host) {
          baseUrl = '';
        }
        connectStream();
      }

      function streamUrl() {
        const base = baseUrl || '';
        return base + '/stream.mjpg?t=' + Date.now();
      }

      function statusUrl() {
        return (baseUrl || '') + '/status';
      }

      function snapshotUrl() {
        return (baseUrl || '') + '/snapshot.jpg';
      }

      function connectStream() {
        if (reconnectTimer) {
          clearTimeout(reconnectTimer);
          reconnectTimer = null;
        }
        setConnection('', '接続中…');
        placeholder.classList.remove('hidden');
        // Set src after a microtask to avoid stale onerror loops.
        streamImg.src = streamUrl();
      }

      function scheduleReconnect() {
        if (reconnectTimer) return;
        setConnection('err', '切断 (2秒後に再接続)');
        reconnectTimer = setTimeout(function () {
          reconnectTimer = null;
          connectStream();
        }, 2000);
      }

      streamImg.addEventListener('load', function () {
        // For MJPEG some browsers don't fire 'load' per frame; this is fine.
        placeholder.classList.add('hidden');
        setConnection('ok', '接続中');
      });

      // Some browsers fire 'load' once for MJPEG; others don't. Use error for reconnect.
      streamImg.addEventListener('error', function () {
        placeholder.classList.remove('hidden');
        scheduleReconnect();
      });

      // Also mark connected when we see status updates with frames.
      async function pollStatus() {
        try {
          const res = await fetch(statusUrl(), { cache: 'no-store' });
          if (!res.ok) throw new Error('status ' + res.status);
          const data = await res.json();
          const frames = typeof data.frames === 'number' ? data.frames : null;
          const w = data.width || 0;
          const h = data.height || 0;
          resText.textContent = (w && h) ? (w + ' x ' + h) : '-';
          frameText.textContent = frames !== null ? String(frames) : '-';

          const now = performance.now();
          if (frames !== null && lastFrameCount !== null && lastFrameTime !== null) {
            const df = frames - lastFrameCount;
            const dt = (now - lastFrameTime) / 1000;
            if (dt > 0 && df >= 0) {
              const fps = df / dt;
              fpsText.textContent = fps.toFixed(1);
            }
          }
          if (frames !== null) {
            lastFrameCount = frames;
            lastFrameTime = now;
          }

          if (frames > 0) {
            placeholder.classList.add('hidden');
            if (connText.textContent !== '切断 (2秒後に再接続)') {
              setConnection('ok', '接続中');
            }
          }
        } catch (e) {
          // Don't force reconnect here; the stream <img> handles reconnect.
          // But show status as unknown if we've never connected.
          if (connText.textContent === '接続中…') {
            setConnection('err', '接続できません');
          }
        }
      }

      function updateTransform() {
        frameWrap.style.transform = 'rotate(' + rotation + 'deg)';
      }

      rotateBtn.addEventListener('click', function () {
        rotation = (rotation + 90) % 360;
        updateTransform();
      });

      fitBtn.addEventListener('click', function () {
        fitMode = !fitMode;
        frameWrap.classList.toggle('actual', !fitMode);
        fitBtn.textContent = fitMode ? '⇔ フィット/実寸' : '⇔ 実寸/フィット';
      });

      fullscreenBtn.addEventListener('click', async function () {
        try {
          if (!document.fullscreenElement) {
            await mainArea.requestFullscreen();
          } else {
            await document.exitFullscreen();
          }
        } catch (e) {
          // ignore
        }
      });

      snapshotBtn.addEventListener('click', async function () {
        try {
          const res = await fetch(snapshotUrl(), { cache: 'no-store' });
          if (!res.ok) throw new Error('snapshot ' + res.status);
          const blob = await res.blob();
          const url = URL.createObjectURL(blob);
          const a = document.createElement('a');
          const ts = new Date().toISOString().replace(/[:.]/g, '-');
          a.href = url;
          a.download = 'usbmirror-snapshot-' + ts + '.jpg';
          document.body.appendChild(a);
          a.click();
          a.remove();
          URL.revokeObjectURL(url);
        } catch (e) {
          alert('スナップショットを取得できませんでした: ' + e.message);
        }
      });

      if (needHostInput) {
        hostBox.classList.add('visible');
        hostInput.value = host;
        applyHostBtn.addEventListener('click', function () { applyHost(hostInput.value); });
        hostInput.addEventListener('keydown', function (e) {
          if (e.key === 'Enter') applyHost(hostInput.value);
        });
      }

      // Initial connect.
      connectStream();
      pollStatus();
      setInterval(pollStatus, 1000);
    })();
  </script>
</body>
</html>
"""#
}

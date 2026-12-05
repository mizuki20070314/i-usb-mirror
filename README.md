# USB Mirror (i-usb-mirror)

iPhone の画面を、USB ケーブルで接続した PC のブラウザにミラーリングする iOS アプリです。  
PC 側に専用ソフトのインストールは不要で、ブラウザだけで表示できます。

## 概要

- iPhone 側: このアプリ（`USBMirror`）を起動して画面配信を開始
- PC 側: ブラウザで `http://172.20.10.1:8080` を開くだけ
- 通信: iPhone の「インターネット共有（USB テザリング）」で作られる USB ネットワークを利用
- 表示方式: MJPEG ストリーム（`/stream.mjpg`）をブラウザの `<img>` で表示

## 仕組み（アーキテクチャ）

```text
┌──────────────────────────────┐            USBケーブル             ┌──────────────────────────────┐
│ iPhone                       │<=================================>│ PC (Windows / macOS / Linux) │
│                              │          Personal Hotspot          │                              │
│  USBMirror app (SwiftUI)     │          (USBテザリング)           │  ブラウザ (Chrome/Edge等)     │
│   - 配信開始UI               │                                    │   http://172.20.10.1:8080    │
│   - デモモード               │                                    │                              │
│                              │  HTTP (port 8080)                  │  ┌────────────────────────┐  │
│  Broadcast Extension         │  ───────────────────────────────>  │  │ Viewer (HTML/JS)       │  │
│   (ReplayKit SampleHandler)  │   GET /           -> HTML          │  │  <img src=/stream.mjpg>│  │
│   - 画面フレーム取得         │   GET /stream.mjpg -> MJPEG        │  │  FPS/解像度/操作       │  │
│   - JPEG化(縮小/間引き)      │   GET /snapshot.jpg -> JPEG        │  └────────────────────────┘  │
│   - ローカルHTTPサーバー     │   GET /status      -> JSON         │                              │
│                              │                                    │  ※ PC側ソフトのインストール不要 │
└──────────────────────────────┘                                    └──────────────────────────────┘
```

補足:
- iPhone が USB テザリング中は、PC から iPhone に `172.20.10.1` で到達できるのが一般的です。
- 同じ Wi-Fi / LAN 上でも動作します（アプリ内に端末の IPv4 アドレス一覧を表示）。

## リポジトリ構成

- `USBMirror/` : SwiftUI アプリ本体（配信開始UI、デモモード、IP表示）
- `USBMirrorBroadcast/` : ReplayKit Broadcast Upload Extension（画面フレーム取得→MJPEG配信）
- `MirrorCore/` : 共有 Swift Package（HTTPサーバー、MJPEG、フレーム管理、テストパターン生成）
- `web/index.html` : PCブラウザ用ビューア（アプリ内にも同内容を埋め込み）
- `scripts/check_html_sync.py` : `web/index.html` と埋め込みHTMLの同一性チェック
- `project.yml` : XcodeGen 設定
- `.github/workflows/ci.yml` : GitHub Actions CI

## 必要要件

- iPhone: iOS 16 以上
- Mac（ビルドする場合）: Xcode 16 以上推奨、XcodeGen
- PC（表示側）: モダンブラウザ（Chrome / Edge / Safari / Firefox 等）
- USB テザリングを使う場合:
  - iPhone の「インターネット共有」が利用可能であること
  - Windows の場合、Apple デバイスアプリ（または iTunes）をインストールして USB テザリング用ドライバを入れておくこと

## インストール

### 方法A: 署名済みIPAを自分で用意する（Windowsでも可）

GitHub Actions の `device-build` ジョブが生成する `USBMirror-unsigned-ipa`（未署名IPA）を使い、以下のいずれかで署名してインストールできます。

- Sideloadly
- AltStore / SideStore
- Apple Developer アカウントを使った各種署名ツール

注意: 未署名IPAはそのままでは実機にインストールできません。お使いのApple ID / 開発者証明書で再署名してください。

### 方法B: Xcodeでビルドする（Mac）

1. XcodeGen をインストール
   ```bash
   brew install xcodegen
   ```
2. プロジェクト生成
   ```bash
   xcodegen generate
   ```
3. `USBMirror.xcodeproj` を Xcode で開く
4. `USBMirror` ターゲットと `USBMirrorBroadcast` ターゲットの Signing（Team）を自分のApple ID / Team に設定
5. 実機の iPhone を選んでビルド・実行

## 使い方

### 1. USBミラーリング（推奨）

1. iPhone の「設定」>「インターネット共有」を ON にする
2. iPhone と PC を USB ケーブルで接続する
3. iPhone で USBMirror アプリを開く
4. 画面配信を開始する
   - アプリ内の配信ボタン（RPSystemBroadcastPickerView）から `USBMirror` を選ぶ
   - またはコントロールセンターの「画面収録」から `USBMirror` を選ぶ
5. PC のブラウザで `http://172.20.10.1:8080` を開く

### 2. デモモード（動作確認 / CI用）

アプリ内の「デモ配信を開始」を押すと、画面収録を使わずにテスト画像（動くバー + 時計 + フレーム番号）を配信します。  
アプリ起動引数 `-demo` を付けると起動時に自動でデモ配信を開始します。

### 3. Wi-Fi / LAN で使う（代替）

USBテザリングが使えない場合は、iPhone と PC を同じネットワークに接続し、アプリ画面に表示される IPv4 アドレス（例: `http://192.168.x.x:8080`）を PC ブラウザで開いてください。

## ビューア機能（ブラウザ）

- MJPEG ライブ表示（`/stream.mjpg`）
- 全画面表示
- 90度回転
- フィット表示 / 実寸表示の切り替え
- スナップショット保存（`/snapshot.jpg`）
- 解像度 / FPS / フレーム数 / 接続状態の表示
- 切断時の自動再接続（2秒ごと）
- `web/index.html` をローカルで開いた場合や `?host=IP:PORT` 指定時は、接続先入力欄が表示されます

## Windows利用時の注意

- iPhone の USB テザリングを Windows で認識するには、Apple デバイスアプリ（または iTunes）に含まれる Apple Mobile Device 関連ドライバが必要です。
- USB 接続後に「インターネット共有」を ON にすると、Windows 側に新しいネットワークアダプタが追加されることがあります。
- ブラウザで開くURLは通常 `http://172.20.10.1:8080` です（環境により異なる場合はアプリ表示のIPを確認）。

## トラブルシューティング

### `http://172.20.10.1:8080` に繋がらない

- iPhone 側で「インターネット共有」が ON か確認
- USB ケーブルを挿し直す
- iPhone 側で配信（またはデモ配信）が開始されているか確認
- Windows の場合、Apple デバイスアプリ / iTunes のドライバが入っているか確認
- アプリ画面に表示される別の IPv4 アドレス（Wi-Fi側）で試す

### インターネット共有が使えない / 表示されない

- キャリア契約やSIMの状態によっては「インターネット共有」が利用できない場合があります。
- その場合は同じWi-Fi/LANに接続し、アプリに表示されるIPアドレスでアクセスしてください。

### 画面が重い / 配信が止まる

- Broadcast Upload Extension のメモリ上限は約 50MB と小さいため、高解像度のままだと不安定になることがあります。
- 本実装では対策として以下を行っています:
  - 最新フレームのみ保持（キューしない）
  - FPS 制限（既定 30fps）
  - 長辺 1280px に縮小
  - JPEG 品質を抑えて転送量を削減
- それでも不安定な場合は、解像度/品質/FPSをさらに下げる調整を検討してください（`USBMirrorBroadcast/SampleHandler.swift`）。

### ブラウザに表示されるが動かない

- ページの「接続先」表示が正しいか確認
- `http://<IP>:8080/status` を開いて `frames` が増えているか確認
- 別ブラウザで試す

## CI（GitHub Actions）

`.github/workflows/ci.yml` で以下を実行します。

1. `core-tests`
   - `MirrorCore` の `swift test`
   - `web/index.html` と埋め込みHTMLの同期チェック（`scripts/check_html_sync.py`）
2. `build-and-simulator`
   - XcodeGen でプロジェクト生成
   - iOS Simulator 向けにビルド
   - `-demo` 起動引数でアプリを起動
   - `curl` で `/status` `/` `/snapshot.jpg` `/stream.mjpg` を検証
   - シミュレータ画面と viewer のスクリーンショットを artifact として保存
3. `device-build`
   - unsigned の iOS 実機向けビルド
   - `USBMirror-unsigned.ipa` を artifact として保存

## 開発メモ

- XcodeGen でプロジェクトを生成するため、`*.xcodeproj` はコミットしていません。
- ローカルHTML（`web/index.html`）と Swift 埋め込み（`MirrorCore/Sources/MirrorCore/ViewerHTML.swift`）は同一内容である必要があります（CIで検証）。
- この環境では Xcode / Swift コンパイラが使えないため、実コンパイルは GitHub Actions（macOS runner）で確認します。

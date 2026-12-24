# Watch all — Native Flutter + `libmpv` Android App

Lean, clean-room Android streaming app named **Watch all** powered by:
- **Native `libmpv` Engine (`media_kit` + `media_kit_video` + `media_kit_libs_video`)** — fast HTTPS playback for MP4, MKV, WebM, HLS (`.m3u8`), DASH (`.mpd`), SRT/VTT/ASS subtitles, playback speed & source switcher
- **Stremio Addon Protocol (`manifest.json`)** — paste any `https://.../manifest.json` or `stremio://...` addon link:
  - `catalog` addons → Home rows
  - `meta` addons → Detail info & series episodes
  - `stream` addons → Sources picker screen
  - `subtitles` addons → Auto-loaded into `libmpv`
- **Streaming Mode / Addon Sources Mode toggle**
- **Direct `manifest.json` & CloudStream `repo.json` support** (URL + raw JSON paste)
- **HTTPS Cloud tab (`https://archive.org`)** — legal public-domain movies out of the box (zero self-hosting!)
- **Direct HTTPS Stream Player** — paste any HTTPS link + optional subtitle URL and play immediately in `libmpv`

## Cloud APK Build (Zero Phone CPU!)
Phone par Flutter/Android SDK ki zaroorat nahi hai:
```bash
gh auth login
bash /data/user/0/ai.antigem/files/home/storage/downloads/publish-watch-all-apk.sh
```
GitHub Actions automatically **`Watch-all-arm64.apk`** build karke **Releases → Latest** par direct download link publish kar dega:
```text
https://github.com/<YOUR_USERNAME>/watch-all-flutter/releases/latest/download/Watch-all-arm64.apk
```

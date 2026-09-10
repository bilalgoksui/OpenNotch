# OpenNotch

Free, open-source Dynamic Island for the MacBook notch. Music, a file shelf, clipboard, and a focus timer — no subscription, no upgrade wall.

Not affiliated with NotchBox or any paid notch app.

## Features

- **Lives in the notch** — hover to expand, click-through everywhere else
- **Now Playing** — Spotify and Apple Music: artwork, title, artist, seek, play/pause, skip
- **File shelf** — drop files onto the notch, drag them out later
- **Clipboard** — last copied texts, one click to copy again
- **Focus timer** — 5 / 15 / 25 / 45 minute countdown on the island
- **Menu bar extra** — show the island, request music access, quit
- **Turkish + English** UI follows macOS language

## Install

macOS 14 or later, ideally a notched MacBook Pro / Air. On a display without a notch it still pins a small island to the top center.

### From source

```bash
git clone https://github.com/bilalgoksui/OpenNotch.git
cd OpenNotch
./Scripts/build.sh
open dist/OpenNotch.app
```

Move `dist/OpenNotch.app` into `/Applications` if you want Launch at Login.

First launch from Finder: right-click the app → **Open**. Then allow **Automation** for Spotify and/or Music when macOS asks (System Settings → Privacy & Security → Automation).

## Use

1. Start a song in Spotify or Apple Music.
2. Move the pointer to the notch — the island expands with the player.
3. Drag files onto the notch to park them. Drag a tile back out to drop it into a folder, Mail, Slack, etc.
4. Open **Tools** for the timer and clipboard.

## Privacy

Everything stays on your Mac. OpenNotch talks to Spotify/Music through Apple Events only to read the current track and send play/pause/skip. Files are copied into `~/Library/Application Support/OpenNotch/Shelf/`.

## License

MIT. Built so people can actually use their notch without paying for it.

---

# OpenNotch (Türkçe)

MacBook çentiği için ücretsiz, açık kaynak Dynamic Island. Müzik, dosya rafı, pano ve odak sayacı. Abonelik yok, “şimdi yükselt” yok.

NotchBox veya başka ücretli uygulamalarla ilgisi yok.

## Özellikler

- **Çentikte durur** — üzerine gelince açılır, geri kalan ekran tıklanabilir kalır
- **Çalan şarkı** — Spotify ve Apple Music: kapak, isim, sanatçı, ilerleme, oynat/duraklat, atla
- **Dosya rafı** — dosyayı çentiğe bırak, sonra tekrar çıkar
- **Pano** — son kopyalanan yazılar
- **Odak sayacı** — 5 / 15 / 25 / 45 dakika
- **Menü çubuğu** — ada, müzik izni, çıkış
- Arayüz macOS dili **Türkçe** ise Türkçe, değilse İngilizce

## Kurulum

macOS 14+, çentikli MacBook önerilir.

```bash
git clone https://github.com/bilalgoksui/OpenNotch.git
cd OpenNotch
./Scripts/build.sh
open dist/OpenNotch.app
```

Açılışta başlatmak için uygulamayı `/Applications` klasörüne taşı.

İlk açılışta sağ tık → **Aç**. Spotify / Müzik için Otomasyon iznini onayla.

## Lisans

MIT.

# Play link

Give someone a URL and fight them. You keep the project files; they can join from a browser (after a web export) or by pasting the same link into **ONLINE JOIN**.

Arcade, Versus, and Training never need this server. Stop it whenever you want, then start it again after an update.

## You host from this PC

1. Optional, for browser play: `tools\export_web.bat` (once per update; the pack is large).
2. Same Wi-Fi: `tools\start_play.bat`
3. Over the internet: `tools\start_play_public.bat` (needs [cloudflared](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/) or ngrok on PATH). Or skip the tunnel and port-forward **8787**.
4. In Syndicate, **ONLINE HOST**. The join link is copied. Send it.
5. They open the link, **or** open Syndicate → **ONLINE JOIN** → paste.

In Settings, **PLAY LINK** cycles **OFF / LAN / PUBLIC**. OFF is the same as `tools\stop_play.bat`.

## Host it somewhere

Copy `tools/netplay` and `build/web` to a VPS. Run `python serve.py --bind 0.0.0.0 --public-base https://your.domain`.

On your machine, `game/play.cfg` (or `user://play.cfg`):

```
http="https://your.domain"
relay="wss://your.domain/ws"
```

Both of you can then use the hosted page. To take that offline, stop the VPS process. To update, replace `build/web` and restart (or just overwrite; `index.html` is served with no-cache).

## Offline

Close the play window, run `tools\stop_play.bat`, or set **PLAY LINK** to OFF. Local play is unchanged.

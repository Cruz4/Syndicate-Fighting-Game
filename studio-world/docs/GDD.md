# Game design document — Studio World

Working title: **Studio World**. Visual/interaction reference: **Coke Music / Habbo-style isometric** (Sulake patterns). No Coca-Cola branding or assets.

## Pillars

1. **Real studio** — Studio 4000 on the host PC is the DAW; not a toy sequencer.
2. **Real social** — AKAsheet on the in-game phone for artists, fans, and releases.
3. **Live presence** — Hear sessions through doors; watch via video/screen when invited.
4. **Creator economy** — Furni, clothes, sponsor gear, optional label HQ.

## Camera & movement

- Isometric bird view, 2D sprites or 2.5D Y-sort.
- **Click-to-walk** on valid tiles (hiliter); optional WASD for accessibility.
- Sit on furni with facing; emotes.

## Spaces

### Home apartment / studio

- Grid footprint tiers: 36 / 60 / 72 / 84 tiles (Coke room sizes as design reference).
- Place floor/wall skins, rotate furni, wall items.
- Required furni types: **PC** (Studio 4000), **phone** (implicit UI), optional **TV/monitor**, ** couch**, **gear props** (sponsor slots).

### Public areas

- Street, plaza, shops (clothes, furni, studio gear catalog).
- **Studio building**: hallways, doors with lights, units leasable for showcase/listening parties.

### Label HQ (late phase)

- Leased wing in a building; roster board, shared lounge, private showcase room.

## Door & session

See [contracts/door-session-states.md](../contracts/door-session-states.md).

- **Hall audio**: muffled bass increases near door; cuts off with distance.
- **In-room**: full DAW stream, voice chat, text, optional webcam + screen on TV furni.
- **Knock**: notification + optional short mic clip; owner accept/deny.

## Avatar & marketplace

- Customizable body, hair, colors; layered clothing.
- Soft currency from activity; premium for cosmetics and room size.
- **Sponsor SKUs**: branded mics, interfaces, monitors (visual + infostand badge; no fake latency stats unless designed as light RPG fluff).

## Economy (open decisions with defaults)

| Item | Default |
|------|---------|
| Soft currency | Earn from visits, parties, daily login |
| Premium | Stripe (align with AKAsheet infra experience) |
| Public unit rent | Soft currency; pays for discovery slot + party scheduling |
| Crypto | Deferred |

Recording always requires **host PC + Studio 4000**; public units do not replace home equipment.

## UI shells

- **Navigator** — Home, Streets, Buildings, Shops, Search player.
- **Infostand** — Selected avatar/furni: motto, now playing, link to AKAsheet profile.
- **Phone** — Full AKAsheet embed.
- **Session HUD** — Door mode, visitor list, mute/kick.

## AKAsheet alignment

| Game feature | AKAsheet feature |
|--------------|------------------|
| Listening party in leased unit | Release Room |
| Share finished track | Vault / First Drop upload |
| Friends in world | `/friends`, `/msgs` |
| Public identity | Artist Home `/profile/[slug]` |

## Out of scope for v1

- Full Studio 4000 collab inside MMO crowd
- macOS host recording (Studio 4000 is Windows-first today)
- User-generated 3D meshes (grid furni only)

## Success metrics (product)

- Time from “enter apartment” to “Studio 4000 focused” < 5 s
- Visitor hears bleed within 200 ms of entering hallway tile range
- Export → AKAsheet upload without leaving game (host)

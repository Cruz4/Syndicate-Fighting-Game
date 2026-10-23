# Example post

Paste these as-is. They show the game. They leave out the PC paths, accounts, and studio password. Those stay in `docs/private/KEEP_FOR_ME.md`.

Attach a picture. A post with no image gets skipped. Good frames, in this order if you only post one: the character select, then a hit on Waffle House or the Warehouse, then the stage select with all four cards.

Shoot them from the game with the window at 1600×900, or with:

```
godot --path game -- --demo=nocturne,iron_bastion --shots=90,160 --shotdir=shots
```

`shots/` is already gitignored.

## One post

Under a normal 280-character limit.

```
Slopboxers Syndicate. A 2D fighter I’ve been building since Oct 17.

Four stages, painted in the game: Civic Plaza, Campus Court, Waffle House in the rain, Syndicate Warehouse.

Keyboard, controller, or phone. The fight runs at 60 ticks a second.
```

That is 232 characters plus the line breaks.

## Four posts, if you want a thread

**1.**

```
Slopboxers Syndicate. A 2D fighter I’ve been building since Oct 17.

Four stages, painted in the game: Civic Plaza, Campus Court, Waffle House in the rain, Syndicate Warehouse.
```

**2.**

```
The roster is original. Byte Brawler, Sauce Boss, Nocturne, Tidal Captain, Commodious Spells, ill Mask, Slipnote, and more.

Each one has their own walk, attacks, and a signature string.
```

**3.**

```
Hold back to block. Parry a hit and you get the turn. Chain lights into a special. Spend meter to swap sides, or to break out of a combo once a round.

Same rules on a pad, a keyboard, or a phone.
```

**4.**

```
Versus, arcade, training, or a link so a second person can join.

Still a project I’m in the middle of. This is what plays today.
```

## Caption if the site allows a longer post

```
Slopboxers Syndicate is a 2D fighter. I started the folder on October 17 and had a playable match the next morning.

The stages are drawn in the game, layer by layer: a day plaza, a campus lobby at golden hour, a diner lot in the rain, and a neon warehouse. The photos I used were references. They are not the background.

The cast is a hip-hop roster with four stats and a signature move each. The fight is a fixed 60-tick sim, so a jab is a jab on every machine. Keyboard, controller, and a landscape phone build.

Versus, arcade, training, and a join link.
```

## Leave out of every post

- Account keys, `secrets.env`, and `config.local.json`
- The studio password and any phone URL that includes it
- Your Windows user folder and the Godot install path
- `docs/private/`
- Names of other games, unless you want the post to be about those games. The one-post draft above does not use them.

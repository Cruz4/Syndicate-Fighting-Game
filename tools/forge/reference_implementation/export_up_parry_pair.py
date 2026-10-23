from pathlib import Path
from PIL import Image, ImageDraw
from scipy import ndimage
import hashlib
import io
import json
import numpy as np
import zipfile

BASE = Path('/workspace/scratch/6f46747c8e27')
SOURCES = {
    'thrown_up': ('exec-e92eb3ed-28d9-4aa4-9f8f-f6b0dc700a39.png', 5, 3, 15, 14, 242, 258),
    'air_parry': ('exec-6165d116-6ee1-4f2d-b46e-0a7e7129be77.png', 4, 2, 8, 7, 242, 258),
}

def extract_source(name, spec):
    filename, cols, rows, count, calibration_index, target_height, target_center_x = spec
    source = Image.open(BASE / 'generated_images' / filename).convert('RGBA')
    pixels = np.array(source)
    labels, _ = ndimage.label(pixels[:, :, 3] >= 64)
    sizes = np.bincount(labels.ravel())
    main_ids = np.argsort(sizes[1:])[::-1][:count] + 1
    main_ids = main_ids[main_ids != 0]
    assert min(sizes[main_ids]) > 10000, (name, sizes[main_ids])
    assert not any(np.any(edge >= 32) for edge in [pixels[0,:,3], pixels[-1,:,3], pixels[:,0,3], pixels[:,-1,3]])
    objects = ndimage.find_objects(labels)
    bodies = []
    for ident in main_ids:
        sy, sx = objects[ident - 1]
        bodies.append({'id': int(ident), 'bounds': (sx.start, sy.start, sx.stop, sy.stop)})
    # Grounded drawings define the authored rows. Some crest/foot regions cross
    # nominal atlas cells; separating connected figures avoids clipping them.
    ordered = []
    bodies.sort(key=lambda b: b['bounds'][3])
    for row in range(rows):
        row_count = min(cols, count - row * cols)
        if row_count <= 0:
            break
        group = sorted(bodies[row * cols:row * cols + row_count],
                       key=lambda b: b['bounds'][0])
        for col, body in enumerate(group):
            body.update(row=row, col=col)
        ordered.extend(group)
    assert len(ordered) == count
    core = np.isin(labels, main_ids)
    _, nearest = ndimage.distance_transform_edt(~core, return_indices=True)
    owner = labels[nearest[0], nearest[1]]
    if True:
        # Body and substantial paint fragments are ownership anchors. Small
        # ink tips follow the nearest fragment, including tips just beyond a
        # nominal column edge. Preserve original RGBA and antialiased edges.
        anchor_ids = np.where(sizes >= 1)[0]
        anchor_ids = anchor_ids[anchor_ids != 0]
        anchor_parent = np.zeros(len(sizes), dtype=labels.dtype)
        for ident in anchor_ids:
            if ident in main_ids:
                anchor_parent[ident] = ident
            else:
                sy, sx = objects[ident - 1]
                cy = (sy.start + sy.stop) / 2
                row = min(rows - 1, int(cy / (source.height / rows)))
                col = min(cols - 1, int(((sx.start + sx.stop) / 2) / (source.width / cols)))
                # Tucked and pitched figures cross nominal grid rows.
                # Route detached drops/trail tips through the authored gutter
                # between this column's consecutive complete bodies.
                limits = [(ordered[r * cols + col]['bounds'][3] +
                           ordered[(r + 1) * cols + col]['bounds'][1]) / 2
                          for r in range(rows - 1)]
                row = int(np.searchsorted(limits, cy))
                anchor_parent[ident] = ordered[row * cols + col]['id']
        _, nearest_anchor = ndimage.distance_transform_edt(~np.isin(labels, anchor_ids), return_indices=True)
        owner = anchor_parent[labels[nearest_anchor[0], nearest_anchor[1]]]
    first = ordered[calibration_index]['bounds']
    scale = target_height / (first[3] - first[1])
    # One calibration and virtual root per complete source-resolution group.
    root_x = (first[0] + first[2]) / 2 - ordered[calibration_index]['col'] * source.width / cols + (256 - target_center_x) / scale
    # The final unused control defines one source-grid reference baseline.
    # Suspended feet are never individually snapped to that baseline.
    row_grounds = {r: first[3] + (r - ordered[calibration_index]['row']) * source.height / rows
                   for r in range(rows)}
    for body in ordered:
        # Keep original RGBA artwork and edge alpha. Ownership is used only to
        # extract one figure where source atlas rows/columns share a gutter.
        mask = owner == body['id']
        ys, xs = np.where(mask & (pixels[:, :, 3] >= 32))
        box = (max(0, int(xs.min()) - 24), max(0, int(ys.min()) - 24),
               min(source.width, int(xs.max()) + 25), min(source.height, int(ys.max()) + 25))
        left, top, right, bottom = box
        patch = pixels[top:bottom, left:right].copy()
        patch[~mask[top:bottom, left:right]] = 0
        body['image'] = Image.fromarray(patch, 'RGBA')
        body['box'] = box
    return {'filename': filename, 'cols': cols, 'rows': rows, 'bodies': ordered,
            'scale': scale, 'root_x': root_x, 'grounds': row_grounds,
            'cell_width': source.width / cols, 'source_height': source.height,
            'calibration_index': calibration_index, 'calibration_height_px': target_height,
            'calibration_center_x': target_center_x}


groups = {key: extract_source(key, spec) for key, spec in SOURCES.items()}
prompts = json.loads((BASE / 'tmp/inkwraith/up_parry_prompts.json').read_text())
SPECS = [
    {'number': 47, 'clip': 'thrown_up', 'title': 'Thrown_Up', 'input': 'Straight-up victim launch',
     'action': 'arch into an involuntary upward launch, lift like a flung splash with downward-lagging coat and ink, compress toward an apex brace and remain airborne in a falling recoil',
     'action_note': 'This optional straight-up launch slot is distinct from sideways thrown and the attacking uppercut. No attacker, landing or standing recovery is drawn. Vertical trajectory, gravity, collision and hitstun transitions remain engine-owned.',
     'hit_level': None, 'end_state': 'airborne_hitstun', 'airborne': True, 'loop': False, 'hold_last_frame': False,
     'terminal_behavior': 'finish cel 014 still airborne in a braced reaction; the engine controls subsequent falling, hitstun and landing states',
     'pose_reference': 'inkwraith_air_l_001.png', 'reference_clearance': 76, 'fixed_local_lift': 0, 'target_reference_y': 354,
     'unused_control': 15, 'control_note': 'Source control 015 calibrates the clip and is not included among the fourteen delivered cels.',
     'timing': None, 'durations': [2]*14, 'startup_count': 0, 'active_count': 0,
     'phase_note': 'Visual beats only: 001-004 upward throw shock, 005-008 lifting recoil, 009-011 apex-like brace, 012-014 continuing airborne reaction. No automatic landing or getup.',
     'phases': ['upward_throw_shock']*4 + ['lifting_recoil']*4 + ['apex_brace']*3 + ['airborne_reaction']*3,
     'frames': [('thrown_up',i) for i in range(14)]},
    {'number': 48, 'clip': 'air_parry', 'title': 'Air_Parry', 'input': 'Parry in air',
     'action': 'raise the near purple forearm into a tucked-knee airborne coat brace, absorb an implied catch into a small wet cuff ripple, release and reset to airborne guard',
     'action_note': 'No opponent or incoming weapon is drawn. The small ripple belongs to the existing forearm and cuff; it is not a separate shield or extra limb. Parry activation, window length, counter behavior, damage and state transitions remain engine-owned.',
     'hit_level': None, 'end_state': 'air_guard', 'airborne': True, 'loop': False, 'hold_last_frame': False,
     'terminal_behavior': 'finish cel 008 in airborne guard; the engine controls parry duration and subsequent state transitions',
     'pose_reference': 'inkwraith_air_l_001.png', 'reference_clearance': 76, 'fixed_local_lift': 0, 'target_reference_y': 354,
     'unused_control': None, 'control_note': 'Final delivered cel 008 is the recovered airborne-guard calibration pose; there is no extra source control.',
     'timing': None, 'durations': [2]*8, 'startup_count': 0, 'active_count': 0,
     'phase_note': 'Visual beats only: ready, raise brace, coat brace, catch, recoil, release, reset and airborne guard. These drawing beats do not assign a gameplay parry window.',
     'phases': ['ready','raise_brace','coat_brace','catch','recoil','release','reset','air_guard'],
     'frames': [('air_parry',i) for i in range(8)]},
]

results = []
all_signatures = []
for spec in SPECS:
    count = len(spec['frames'])
    start_count = spec['startup_count']
    active_end = start_count + spec['active_count']
    durations = spec['durations']
    if spec['timing'] is not None:
        assert [sum(durations[:start_count]), sum(durations[start_count:active_end]),
                sum(durations[active_end:])] == spec['timing']
    folder = BASE / f"exports/inkwraith/{spec['number']:02d}_{spec['clip']}"
    (folder / 'frames').mkdir(parents=True, exist_ok=True)
    contact = Image.new('RGB', (1024, ((count + 3) // 4) * 256), '#9da2ad')
    draw = ImageDraw.Draw(contact)
    records, hashes = [], set()
    tick = 0
    for index, (group_name, source_index) in enumerate(spec['frames']):
        group = groups[group_name]
        body = group['bodies'][source_index]
        source_x = group['root_x'] + body['col'] * group['cell_width'] - body['box'][0]
        source_ground = group['grounds'][body['row']] - body['box'][1]
        target_sole = spec['target_reference_y']
        inverse = 1 / group['scale']
        transform = (inverse, 0., source_x - 256 * inverse,
                     0., inverse, source_ground - target_sole * inverse)
        frame = body['image'].transform((512, 512), Image.Transform.AFFINE, transform,
                                       resample=Image.Resampling.BICUBIC)
        filename = f"inkwraith_{spec['clip']}_{index+1:03d}.png"
        frame.save(folder / 'frames' / filename, optimize=True)
        alpha = frame.getchannel('A')
        bounds = alpha.point(lambda a: 255 if a >= 32 else 0).getbbox()
        digest = hashlib.sha256(frame.tobytes()).hexdigest()
        assert frame.mode == 'RGBA' and frame.size == (512, 512)
        assert alpha.getextrema()[0] == 0 and alpha.getextrema()[1] >= 250
        # Maintain the approved airborne reference scale and clear padded borders.
        padding = 32
        assert bounds and min(bounds[:2]) >= padding and max(bounds[2:]) <= 512 - padding, (filename, bounds)
        assert not spec['airborne'] or bounds[3] < 430, (filename, bounds)
        assert digest not in hashes
        hashes.add(digest)
        phase = spec['phases'][index]
        records.append({'frame': index + 1, 'file': 'frames/' + filename,
                        'phase': phase,
                        ('start_preview_tick' if spec['timing'] is None else 'start_gameplay_tick'): tick,
                        ('duration_preview_ticks' if spec['timing'] is None else 'duration_gameplay_ticks'): durations[index],
                        'visible_clearance_to_virtual_ground_px': 430 - bounds[3],
                        'solid_alpha_bounds': list(bounds), 'sha256_pixels': digest,
                        'source_group': group_name, 'source_drawing': source_index + 1})
        tick += durations[index]
        row, col = divmod(index, 4)
        thumb = frame.resize((256, 256), Image.Resampling.LANCZOS)
        contact.paste(thumb, (col * 256, row * 256), thumb)
        draw.text((col * 256 + 8, row * 256 + 8), f"{spec['number']:02d} / {index+1:02d}", fill='white')
    assert tick == sum(durations)
    signature = hashlib.sha256((str(count) + ':' + ':'.join(r['sha256_pixels'] for r in records[:3])).encode()).hexdigest()
    all_signatures.append(signature)
    used = sorted({key for key, _ in spec['frames']})
    manifest = {
        'character': 'Inkwraith', 'queue_number': spec['number'], 'clip': spec['clip'],
        'input': spec['input'], 'action': spec['action'], 'action_note': spec['action_note'], 'hit_level': spec['hit_level'],
        'frame_count': count, 'canvas': {'width': 512, 'height': 512},
        'format': 'RGBA PNG', 'transparent_background': True, 'facing': 'right',
        'origin': {'x': 256, 'y': 430}, 'nominal_neutral_height_px': 320,
        'loop': spec['loop'], 'end_state': spec['end_state'],
        'hold_last_frame': spec['hold_last_frame'], 'reference': 'inkwraith_idle_001.png',
        'pose_reference': spec['pose_reference'],
        'airborne_clip': spec['airborne'], 'nominal_crouch_height_px': 188,
        'gameplay_frames': (None if spec['timing'] is None else dict(zip(['startup', 'active', 'recovery'], spec['timing']), hz=60, total=tick)),
        'playback': {'order': 'ascending filename',
                     ('cel_duration_preview_ticks' if spec['timing'] is None else 'cel_duration_gameplay_ticks'): durations,
                     'hz': 60, 'duration_seconds': tick / 60,
                     'terminal_behavior': spec['terminal_behavior'],
                     'active_cels': None if spec['timing'] is None else list(range(start_count + 1, active_end + 1)),
                     'timing_note': ('Suggested visual preview cadence only; no gameplay timing supplied. ' if spec['timing'] is None else f"Preserves supplied {'/'.join(map(str, spec['timing']))} timing at 60 Hz. ") + spec['phase_note']},
        'root_motion': {'embedded_translation': False, 'trajectory_owner': 'engine',
                        'note': 'Local pose articulation only; game movement and state transitions remain engine-owned.'},
        'alignment': {'method': 'fixed approved-pose calibration and source-grid registration per clip; no individual pose fitting',
                      'per_frame_rescale': False, 'per_frame_horizontal_recenter': False,
                      'virtual_ground_y': 430,
                      'control_reference_clearance_px': spec['reference_clearance'],
                      'fixed_local_lift_px': spec['fixed_local_lift'],
                      'unused_source_control_drawing': spec['unused_control'],
                      'vertical_registration': 'fixed source-grid baseline from the approved-pose calibration drawing; individual soles are not snapped or recentered',
                      'per_frame_bottom_pinning': False,
                      'source_groups': {key: {'source_file': groups[key]['filename'],
                                             'uniform_source_pixel_scale': groups[key]['scale'],
                                             'source_horizontal_root': groups[key]['root_x'],
                                             'calibration_drawing': groups[key]['calibration_index'] + 1,
                                             'reference_pose_height_px': groups[key]['calibration_height_px'],
                                             'reference_pose_center_x': groups[key]['calibration_center_x'],
                                             'source_row_grounds': groups[key]['grounds']}
                                        for key in used}},
        'first_three_cel_signature': signature,
        'generation': {'mode': 'built-in image generation',
                       'source_prompts': {key: prompts[key] for key in used}},
        'source_brief': {'file': '20_inkwraith.md',
                         'sha256': hashlib.sha256((BASE / 'project_sources/24-20_inkwraith.md').read_bytes()).hexdigest()},
        'source_animation_bible_sha256': hashlib.sha256((BASE / 'project_sources/03-ANIMATION_BIBLE.md').read_bytes()).hexdigest(),
        'drawing_note': 'One fixed scale and horizontal root per clip, calibrated to the approved 242 px compact airborne reference. Fixed source-grid registration preserves torso pitch, recoil and limb extension without individual pose fitting, rotation, recentering or sole pinning. ' + spec['control_note'] + ' All action poses are image-generated; code only extracts, uniformly registers and packages original source RGBA.',
        'verification': {'separate_pngs': count, 'unique_pixel_hashes': count,
                         'all_canvas_sizes_identical': True, 'all_images_have_real_alpha': True,
                         'solid_art_stays_inside_padded_canvas': True,
                         'timing_sums_match_supplied_frame_data': None if spec['timing'] is None else True,
                         'loop_wrap_visual_review': 'checked first/last alignment' if spec['loop'] else 'not applicable',
                         'visual_animation_review': 'pending user review'},
        'frames': records,
    }
    (folder / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    (folder / 'README.txt').write_text(
        f"INKWRAITH — {spec['number']:02d} {spec['title'].upper()} ({spec['input']})\n"
        f"{count} separate transparent 512 x 512 PNG animation drawings.\n"
        f"Action: {spec['action']}.\n"
        f"Note: {spec['action_note']}\n"
        'Facing right. Fixed virtual origin / ground: (256, 430).\n'
        'All delivered cels remain airborne. No landing or recovered standing guard.\n'
        f"Play once in filename order, 001 through {count:03d}.\n"
        f"Terminal display: {spec['terminal_behavior']}.\n"
        f"Suggested visual preview: 2 ticks per cel at 60 Hz; {tick} ticks total.\n"
        'No gameplay timing or active window is supplied. Preview cadence does not set state duration.\n'
        f"{spec['phase_note']}\n"
        f"{spec['control_note']}\n"
        'Each clip uses one fixed approved-pose scale and fixed source-grid registration.\n'
        f"Reference clearance: {spec['reference_clearance']} px; shared local registration lift: {spec['fixed_local_lift']} px.\n"
        'These are fixed reference offsets, not a world-space trajectory. Engine owns attachment and travel.\n'
        'Individual poses are not fitted, rotated, recentered or snapped by their feet.\n'
        'Keep full PNG canvases; do not trim, recenter or resize individual frames on import.\n'
        'Creation: built-in image generation. Source prompts are recorded in manifest.json.\n'
        'Visual animation acceptance remains pending user review; no in-engine test has been performed.\n')
    archive_path = BASE / f"Inkwraith_{spec['number']:02d}_{spec['title']}_{count}_Frames.zip"
    with zipfile.ZipFile(archive_path, 'w', zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(folder.rglob('*')):
            if path.is_file():
                archive.write(path, path.relative_to(folder))
    with zipfile.ZipFile(archive_path) as archive:
        assert archive.testzip() is None
        names = sorted(n for n in archive.namelist() if n.endswith('.png'))
        assert names == [f"frames/inkwraith_{spec['clip']}_{i:03d}.png" for i in range(1, count + 1)]
        assert len(archive.namelist()) == count + 2
        for filename in names:
            frame = Image.open(io.BytesIO(archive.read(filename)))
            assert frame.mode == 'RGBA' and frame.size == (512, 512)
    contact.save(BASE / f"tmp/inkwraith/{spec['clip']}_export_review.png")
    results.append({'clip': spec['clip'], 'archive': str(archive_path), 'png_count': count,
                    'timing': spec['timing'], 'first_three_cel_signature': signature,
                    'zip_bytes': archive_path.stat().st_size,
                    'frame_bounds': [record['solid_alpha_bounds'] for record in records]})
assert len(set(all_signatures)) == 2
for existing in BASE.glob('exports/inkwraith/*/manifest.json'):
    other = json.loads(existing.read_text())
    if other.get('queue_number', 0) < 47:
        assert other.get('first_three_cel_signature') not in all_signatures
print(json.dumps(results, indent=2))

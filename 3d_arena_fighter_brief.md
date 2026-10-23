# Project Brief: 3D Arena Fighting Game (Blender + Cursor AI Pipeline)

## 1. Executive Summary & Architecture
*   **Goal:** Build a high-fidelity, polished, modern 3D Arena Fighting game featuring full 360-degree combat movement.
*   **Target Engine:** **Blender (Python Runtime Integration)**. The game logic, loop, controls, and rendering will be driven entirely via Blender's Python API (`bpy`) running directly inside the viewport. No Unity or Unreal Engine required.
*   **Development Driver:** **Cursor AI IDE** connected directly via **Blender MCP (Model Context Protocol)**. This link allows Cursor to read the active Blender scene state, program gameplay handlers, assign materials, and execute live code commands within Blender.
*   **Visual Target:** Ultra-crisp, high-fidelity 4K next-gen graphics using modern lighting, soft shadows, and clean meshes. No low-res 1998 retro pixel blocks.

---

## 2. Camera & Gameplay Style (For Coding & Assembly Agents)
*   **Camera Style:** **Isometric / High-Angle Top-Down Arena Camera**. The camera must be dynamic, tracking the midpoint between Player 1 and Player 2. It should automatically zoom out slightly when fighters separate and zoom in as they engage, always keeping both players sharply composed on-screen.
*   **Movement Controls:** Full 360-degree analog/directional freedom. 
    *   **Player 1:** Keyboard WASD keys.
    *   **Player 2:** Keyboard Arrow keys (or gamepad support mapped via Python).
*   **Combat Mechanics:** Rigid 3D collision boxes attached to weapon/fist nodes. Real-time hit registration, damage metrics, knockbacks scaling with health/damage ratios, hit-stun pauses, and a persistent 4K Screen Space UI for health gauges.

---

## 3. Asset Blueprint (For Art & Sprite-Brainstorming Agents)
*Dear Asset Generation AI: Generate only modern, highly polished 3D assets conforming to the following requirements. Do not output 2D sheets, flat graphics, or low-poly pixelated blocks.*

### A. 3D Character Models
*   **Format:** Rigid `.FBX` or `.OBJ` files with a unified skeletal rig (Armature) ready for animation mapping.
*   **Texture Requirements:** Separate high-resolution 4K PBR texture maps (Base Color/Albedo, Roughness, Metallic, and Normal Maps) to guarantee crisp rendering under advanced lighting profiles.
*   **Required Animation Sequences (Baked into the rig or exported as separate clear files):**
    1.  `Idle` (Combat-ready resting pose)
    2.  `Move_Forward` / `Move_360` (Smooth running or strafing cycles)
    3.  `Light_Attack` (Fast punch/slash combo frame data)
    4.  `Heavy_Attack` (Slower wind-up, high knockback attack frame data)
    5.  `Hit_Stun` (Flinch reaction when damage is absorbed)
    6.  `Knockdown` / `Defeat` (Falling to the floor)

### B. Environment Assets
*   **Arena Elements:** High-fidelity floor textures, stone/cyberpunk boundary walls, dynamic pillars or interactive props matching a cohesive theme.

---

## 4. Technical Pipeline: Connecting Cursor to Blender via MCP

Follow these precise steps to connect Cursor directly to your open Blender app so the AI can build out your project:

### Step 1: Install the Package Manager
1. Download and install the **uv** package manager (the fastest Python package manager used to launch the MCP helper seamlessly).
   * *Windows (PowerShell):* `powershell -c "irm https://astral.sh/uv/install.ps1 | iex"`
   * *Mac/Linux:* `curl -LsSf https://astral.sh/uv/install.sh | sh`

### Step 2: Configure the Blender MCP Server inside Cursor
1. Open the **Cursor** application.
2. Navigate to Settings: Click the **Gear Icon** (top right or bottom left near your profile depending on your version).
3. Select **Tools & MCPs** from the menu.
4. Click **Add New Global MCP Server** (or "Add Custom MCP") and paste the configuration configuration:
   * **Name:** `blender-mcp`
   * **Type:** `command`
   * **Command:** `uvx blender-mcp`

### Step 3: Install the Blender Add-on
1. Download the official `addon.py` script provided by the Blender MCP repository (or instruct Cursor to generate it for your version).
2. Open **Blender** -> Go to **Edit** -> **Preferences** -> **Add-ons** -> Click **Install**.
3. Select the `addon.py` file, click install, and ensure the checkbox next to **Blender MCP** is explicitly checked.
4. Press 'N' on your keyboard inside the Blender 3D Viewport to open the sidebar. Select the **BlenderMCP** tab and click **Connect** (Defaulting to Port 9876).

---

## 5. Sequential Execution Prompts for the Coding Agent
*Once your folders are set up and Blender is connected to Cursor, open Cursor's Composer panel (`Ctrl + I` or `Cmd + I`) and execute these prompts step-by-step:*

1.  **Prompt 1 (Scene & Engine Initialization):** 
    > *"Inspect my open Blender scene using blender-mcp. Build a 3D rectangular combat arena floor with raised boundary walls that block movement. Set up a dynamic gameplay camera at a fixed high-angle isometric perspective tracking the origin point."*
2.  **Prompt 2 (Asset Import & Rig Assignment):** 
    > *"Locate my generated 3D assets folder. Import the character model for Player 1 and Player 2 into the Blender viewport. Map their custom 4K textures cleanly to their Principled BSDF materials so they render crisply on a 4K viewport setup."*
3.  **Prompt 3 (Game Loop & Controls Scripting):** 
    > *"Write an active modal operator script in Python to run a 60 FPS real-time game loop inside the Blender viewport. Bind Player 1 to WASD movement controls and Player 2 to the Arrow keys. Ensure players face each other automatically as they navigate the arena."*
4.  **Prompt 4 (Combat Mechanics & Hitboxes):** 
    > *"Program a collision matrix system. When Player 1 hits 'J' or 'K', trigger their Attack animation sequence. Track their weapon armature bones using precise custom collision meshes. If an attack mesh intersects with Player 2's model, apply damage, calculate a physics knockback push away from the attacker, and transition Player 2 into their Hit_Stun animation."*
5.  **Prompt 5 (Polishing, UI, & Game Loop Reset):** 
    > *"Render a custom Blender BGL or Grease Pencil screen space overlay tracking real-time Health bars for both players at the top of the 4K viewport. Add logic stating that if a player's health drops to 0, freeze movement, display a 'KO' screen overlay, and present a restart function."*
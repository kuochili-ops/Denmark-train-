# Øresundståg 4513 — 3D Model & WebGL Viewer

Interactive Three.js WebGL showcase and procedural glTF 2.0 (`.glb`) 3D model of an **Øresundståg X31K (4513)** train.

## Features
- **glTF 2.0 (`.glb`) 3D Model**: Iconic black rubber diaphragm nose (*gummitryne*), cab number `4513`, headlights & taillights, windshield wiper, Scharfenberg coupler, `øresundståg` side livery, red door accent stripes, roof HVAC & pantograph, and 3 bogies with flanged railway wheels.
- **Interactive WebGL Viewer**: Orbit/zoom/pan controls, camera presets (Photo Angle, Nose Close-up, Side Profile, Roof & Pantograph), Station Diorama / Studio Turntable toggle, and one-click `.glb` download.

## Files
- `index.html` — Interactive Three.js WebGL viewer (GitHub Pages entry point)
- `oresundstag_4513.glb` — Standalone glTF 2.0 3D model
- `generate_oresundstag.ps1` — Zero-dependency PowerShell + C# script to regenerate the `.glb`
- `serve.ps1` — Lightweight local preview server for Windows

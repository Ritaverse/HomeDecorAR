# HomeDecorAR

AI-powered iOS AR home decor app. Describe what you want with your voice or in text, and the app finds (Sketchfab) or generates (Meshy) a 3D model and drops it into your room via ARKit/RealityKit. Drag, rotate, and scale objects with native gestures. Save scenes locally so they re-localize when you come back.

## Repo layout

```
ios/HomeDecorAR/   # SwiftUI + RealityKit app source
backend/proxy/     # Cloudflare Worker that orchestrates Claude + Sketchfab + Meshy
```

## Backend setup (do this first)

```bash
cd backend/proxy
npm install
npx wrangler secret put CLAUDE_API_KEY     # your Anthropic key
npx wrangler secret put SKETCHFAB_TOKEN    # https://sketchfab.com/settings/password — API token
npx wrangler secret put MESHY_API_KEY      # https://www.meshy.ai/api
npm run dev                                # serves on http://localhost:8787
```

**Stub mode for iOS development**: if `CLAUDE_API_KEY` is unset, the worker falls back to a canned SSE flow that uses Apple's public AR Quick Look USDZ samples. This lets you exercise the full iOS UI (status, candidates, ask_user, generation_progress, finalize) without burning credits. Just `npm run dev` with no secrets configured.

Smoke test:

```bash
curl -N -X POST http://localhost:8787/decorate \
  -H 'Content-Type: application/json' \
  -d '{"prompt":"a small monstera plant in a terracotta pot","conversation_id":"test-1"}'
```

You should see SSE events stream back: `status`, `candidates`, `finalize`.

## iOS setup

The repo ships [ios/project.yml](ios/project.yml) instead of a checked-in `.xcodeproj`. Generate the project once with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
cd ios && xcodegen generate
open HomeDecorAR.xcodeproj
```

Then in Xcode:

1. Select the **HomeDecorAR** target → Signing & Capabilities → set your **Team**.
2. (Optional) Edit `BackendBaseURL` in `Resources/Info.plist` to point at your deployed Worker. Defaults to `http://localhost:8787` — when running on a real iPhone over Wi-Fi, change it to your Mac's LAN IP (e.g. `http://192.168.1.42:8787`).
3. Pick a real iPhone as the run destination — ARKit doesn't run in the Simulator.

Camera, Microphone, and Speech Recognition usage descriptions are already in Info.plist. No entitlements required for v1.

### Offline AR smoke test (no backend)

Once the app launches on device and you've granted camera permission, tap an empty area of the AR view. A small teal cube drops at the tap point with drag/rotate/pinch gestures installed. This validates the AR pipeline without needing the backend running.

## Verifying end-to-end

1. **AR baseline** — point the camera at the floor; tap the mic and say *"a wooden chair"*. Expect a search result list; pick one; the model lands on the floor and you can drag/rotate/pinch it.
2. **Generate path** — say *"a glowing crystal mushroom lamp"*. Claude should call `ask_user` offering search picks vs. Meshy generation. Pick *Generate*. Watch the progress sheet for ~90s.
3. **Persistence** — decorate a corner with 2-3 items, hit the stack icon → *Save current*. Quit and reopen, tap a saved scene, point the camera at the same corner, and the room re-anchors.

## Architecture

```
PromptInputView ─► PromptCoordinator ─► /decorate (SSE)
                                            │
                                            ▼
                            Claude (tool use) ─┬─ search_sketchfab
                                               ├─ generate_3d_meshy
                                               ├─ ask_user
                                               └─ finalize
                                            │
                                            ▼
                              ModelDownloader ─► ARSceneViewModel
                                            │
                                            ▼
                                    RealityKit AR scene
                                            │
                                            ▼
                              ARWorldMap + Core Data
```

See [ios/HomeDecorAR/Prompt/PromptCoordinator.swift](ios/HomeDecorAR/Prompt/PromptCoordinator.swift) and [backend/proxy/src/index.ts](backend/proxy/src/index.ts) for the orchestration.

## Out of scope for v1

Multi-user collaboration, cloud sync, lighting estimation matching, semantic placement ("on the desk"), Android, in-app purchases.

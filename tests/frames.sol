#!/usr/bin/env sol
Unix = use "sol/lib/unix".
S = use "support".
Frames = use "framecore".
>! _ = S.ensureRoot Unit;
  _ = S.need (Unix.removeIfExists "evidence/frame-results.json");
  Frames.checkFrames Unit.

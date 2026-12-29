# Intent: build the native macOS app: the FP-RISC program as a library, the Swift shell around
# it, and the bundle, signed for this machine. It replaces native/build.sh. Everything is
# built in a scratch folder inside the output folder, removed afterwards (after a failure
# too), so a failed build leaves the last good app in place. Standard output carries one
# line, the app's path, which the `grapher` launcher opens; the tools write to standard error.
# Run it from the repository root (the launcher does):
#   sol native/build.sol [OUTPUT-FOLDER]
# FPR names the compiler; it needs `fpr build --embed`.
# (The process helpers of Sol's "build" library, written out: `use "build"` from this folder
# would find native/build.sol.)
setting name fallback = case unwrap (Env.get name) of
  EnvText value -> if value == "" then fallback else value
| EnvMissing -> fallback.
query argv = ProcessResult status out err = unwrap (Proc.runNow (ProcessSpec argv "" [] "" 0));
  if status == 0 then String.trim out else error "{argv}: {err}".
command argv = status = unwrap (Proc.streamNow (ProcessSpec argv "" [] "" 0));
  if status == 0 then Unit else error "exit {status}: {argv}".

complain text = _ = IO.stderrText text; Unit.

# One tool, its output on standard error, unless an earlier step failed.
step went argv = went and unwrap (Proc.streamNow (ProcessSpec (["sh", "-c", "exec \"$@\" >&2", "sh"] + argv) "" [] "" 0)) == 0.

install went mode from to = step went ["install", "-m", mode, from, to].

bundle output scratch =
  compiler = setting "FPR" "fpr";
  library = step True [compiler, "build", "native/main.fpr", "--embed", "--with", "native/bridge.c",
    "--link", "-Wl,-exported_symbol,_grapher_run", "-o", "{scratch}/libGrapher.dylib"];
  _ = if library then Unit else complain "Grapher needs an FP-RISC compiler with 'fpr build --embed' support. Use FPR and FPR_HOME to select an embedding-capable checkout.\n";
  shell = step library ["swiftc", "-swift-version", "6", "-parse-as-library", "-module-cache-path", "{scratch}/swift-cache",
    "-import-objc-header", "native/bridge.h", "-L", scratch, "-lGrapher",
    "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
    "native/Transport.swift", "native/Grapher.swift", "-o", "{scratch}/FPRGrapher"];
  app = "{output}/FP-RISC Grapher.app";
  made = step shell ["mkdir", "-p", "{app}/Contents/MacOS", "{app}/Contents/Frameworks", "{app}/Contents/Resources"];
  plist = install made "644" "native/Info.plist" "{app}/Contents/Info.plist";
  icon = install plist "644" "native/AppIcon.icns" "{app}/Contents/Resources/AppIcon.icns";
  binary = install icon "755" "{scratch}/FPRGrapher" "{app}/Contents/MacOS/FPRGrapher";
  placed = install binary "755" "{scratch}/libGrapher.dylib" "{app}/Contents/Frameworks/libGrapher.dylib";
  signed = step (step placed ["codesign", "--force", "--sign", "-", "{app}/Contents/Frameworks/libGrapher.dylib"]) ["codesign", "--force", "--sign", "-", app];
  # mark the bundle as updated after replacing its resources
  (step signed ["touch", app], app).

>! _ = if query ["uname", "-s"] == "Darwin" then Unit else (_ = complain "The native Grapher app requires macOS.\n"; Script.exit 1);
  wanted = case args Unit of folder :: _ -> folder | [] -> "build/native";
  _ = command ["mkdir", "-p", wanted];
  output = query ["sh", "-c", "cd \"$1\" && pwd -P", "sh", wanted];
  scratch = query ["mktemp", "-d", "{output}/build.XXXXXX"];
  (went, app) = bundle output scratch;
  _ = command ["rm", "-rf", scratch];
  if went then print app else Script.exit 1.

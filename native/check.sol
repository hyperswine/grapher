# Intent: check a built native app: its signature holds, and a smoke program linked against the
# app's own library runs. It replaces native/check.sh. The smoke program is built in a
# scratch folder, removed afterwards whether or not the check passed.
# Run it from the repository root (the launcher does):
#   sol native/check.sol [APP]
# (The process helpers of Sol's "build" library, written out: `use "build"` from this folder
# would find native/build.sol.)
query argv = ProcessResult status out err = unwrap (Proc.runNow (ProcessSpec argv "" [] "" 0));
  if status == 0 then String.trim out else error "{argv}: {err}".
command argv = status = unwrap (Proc.streamNow (ProcessSpec argv "" [] "" 0));
  if status == 0 then Unit else error "exit {status}: {argv}".

step went argv = went and unwrap (Proc.streamNow (ProcessSpec argv "" [] "" 0)) == 0.

smoke app frameworks scratch =
  signed = step True ["codesign", "--verify", "--deep", "--strict", app];
  built = step signed ["swiftc", "-D", "GRAPHER_SMOKE", "-swift-version", "6", "-parse-as-library", "-module-cache-path", "{scratch}/swift-cache",
    "-import-objc-header", "native/bridge.h", "-L", frameworks, "-lGrapher",
    "-Xlinker", "-rpath", "-Xlinker", frameworks,
    "native/Transport.swift", "native/Grapher.swift", "native/Smoke.swift", "-o", "{scratch}/smoke"];
  step built ["{scratch}/smoke"].

>! root = query ["pwd", "-P"];
  app = case args Unit of given :: _ -> given | [] -> "{root}/build/native/FP-RISC Grapher.app";
  frameworks = query ["sh", "-c", "cd \"$1/Contents/Frameworks\" && pwd -P", "sh", app];
  scratch = query ["mktemp", "-d"];
  went = smoke app frameworks scratch;
  _ = command ["rm", "-rf", scratch];
  if went then Unit else Script.exit 1.

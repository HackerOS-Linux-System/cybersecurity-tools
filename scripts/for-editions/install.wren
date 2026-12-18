#!/usr/bin/env wren
// ─────────────────────────────────────────────────────────────────────────────
// HackerOS cybersecurity-tools — installer for editions (live-build hooks)
//
//   wren install.wren              full install:
//                                    download pack.tar.gz, unpack it, chmod a+x on
//                                    everything, copy the contents to /usr/local/bin/
//
//   wren install.wren --default    minimal install:
//                                    only `hct` and `cybersec` are taken from the
//                                    archive (chmod a+x) and put in /usr/bin/ —
//                                    everything else in the archive is ignored
//
//   wren install.wren --version X  use release X instead of the VERSION below
//   wren install.wren --help
//
// Written for a live-build chroot hook: no tty, no sudo, a bare PATH, root user.
// Needs plain wren-console as `wren` (HackerOS repo: tools/wren/install-wren.sh),
// tar, gzip and curl (or wget).
// Exit code 0 = installed, non-zero = failed (so the hook fails the build).
//
// Environment overrides (mostly for testing):
//   CYBERSEC_VERSION   release tag            (default: VERSION below)
//   CYBERSEC_URL       full URL of the pack   (default: the GitHub release URL)
//   CYBERSEC_BIN_DIR   full-install target    (default: /usr/local/bin)
//   CYBERSEC_USR_DIR   --default target       (default: /usr/bin)
// ─────────────────────────────────────────────────────────────────────────────
import "os" for Process
import "io" for File, Stdout, Stderr

// Release of HackerOS-Linux-System/cybersecurity-tools to install.
// It is used verbatim as the tag in the URL, so write it exactly as the tag is
// named on GitHub (e.g. "0.2" or "v0.2").
var VERSION = "v0.1"

var REPO_URL = "https://github.com/HackerOS-Linux-System/cybersecurity-tools"
var PACK_NAME = "pack.tar.gz"
var FULL_DIR = "/usr/local/bin"
var DEFAULT_DIR = "/usr/bin"

// Files kept by `--default` (matched by file name, wherever they sit in the archive).
var DEFAULT_FILES = ["hct", "cybersec"]

// ── helpers ──────────────────────────────────────────────────────────────────
// Process.exec has no shell, no stdin and reports 0 for a signal-killed child, so:
// run through /bin/sh, give it our stdin and report 128+n for a signal.
var system = Fn.new {|cmd|
  Stdout.flush()
  var inner = "if (: </proc/%(Process.pid)/fd/0) 2>/dev/null; then exec </proc/%(Process.pid)/fd/0; fi\n" + cmd
  // the outer shell survives a signal that kills the inner one and turns it into 128+n
  return Process.exec("/bin/sh", ["-c", "/bin/sh -c \"$1\"\nexit $?", "sh", inner])
}
var quit = Fn.new {|code|
  Stdout.flush()
  Process.exit(code)
}
var eprint = Fn.new {|text|
  Stdout.flush()
  Stderr.write(text)
}
var log = Fn.new {|msg| System.write("[cybersec-install] " + msg + "\n") }
var warn = Fn.new {|msg| eprint.call("[cybersec-install] warning: " + msg + "\n") }
var die = Fn.new {|msg, code|
  eprint.call("[cybersec-install] ERROR: " + msg + "\n")
  quit.call(code)
}
// Quote a string for /bin/sh.
var sq = Fn.new {|s| "'" + s.replace("'", "'\\''") + "'" }
// Runs a shell command. Returns true on exit code 0.
var sh = Fn.new {|cmd| system.call(cmd) == 0 }
// stdout of a command, trimmed (through a private temp dir; there are no pipes in exec()).
var capture = Fn.new {|cmd|
  var dir = "/tmp/.cybersec-cap-%(Process.pid)"
  if (!sh.call("mkdir -m 700 '" + dir + "'")) die.call("cannot create " + dir, 1)
  sh.call("(\n" + cmd + " 2>/dev/null\n) > '" + dir + "/out'")
  var out = File.exists(dir + "/out") ? File.read(dir + "/out") : ""
  sh.call("rm -rf '" + dir + "'")
  return out.trim(" \t\n\r\x0b\x0c")
}
var have = Fn.new {|tool| sh.call("command -v " + sq.call(tool) + " >/dev/null 2>&1") }
var getenvOr = Fn.new {|name, fallback|
  var v = capture.call("printf '\%s' \"$" + name + "\"")
  return v == "" ? fallback : v
}

// ── arguments ────────────────────────────────────────────────────────────────
var usage = Fn.new {
  System.write("Usage: wren install.wren [--default] [--version X] [--help]\n\n" +
    "  (no flags)     unpack the whole pack to /usr/local/bin/ (everything chmod a+x)\n" +
    "  --default      take only hct and cybersec from the pack -> /usr/bin/ (chmod a+x)\n" +
    "  --version X    install release X instead of the built-in VERSION (" + VERSION + ")\n" +
    "  -h, --help     this text\n")
}

var defaultMode = false
var version = getenvOr.call("CYBERSEC_VERSION", VERSION)

var args = Process.arguments
var i = 0
while (i < args.count) {
  var v = args[i]
  if (v == "--default") {
    defaultMode = true
  } else if (v == "--version") {
    i = i + 1
    if (i >= args.count || args[i] == "") die.call("--version needs a value", 2)
    version = args[i]
  } else if (v.startsWith("--version=")) {
    version = v.replace("--version=", "")
    if (version == "") die.call("--version needs a value", 2)
  } else if (v == "-h" || v == "--help") {
    usage.call()
    quit.call(0)
  } else {
    eprint.call("[cybersec-install] unknown argument: " + v + "\n")
    usage.call()
    quit.call(2)
  }
  i = i + 1
}

var url = getenvOr.call("CYBERSEC_URL", REPO_URL + "/releases/download/" + version + "/" + PACK_NAME)
var targetDir = defaultMode ? getenvOr.call("CYBERSEC_USR_DIR", DEFAULT_DIR) :
                              getenvOr.call("CYBERSEC_BIN_DIR", FULL_DIR)

// ── temporary workspace (always cleaned up) ──────────────────────────────────
var tmp = capture.call("mktemp -d /tmp/cybersec-install.XXXXXX")
if (tmp == "") tmp = capture.call("mktemp -d /var/tmp/cybersec-install.XXXXXX")
if (tmp == "") die.call("cannot create a temporary directory (is /tmp writable?)", 1)

var cleanup = Fn.new { sh.call("rm -rf " + sq.call(tmp)) }
// Fail path that still removes the temp dir.
var fail = Fn.new {|msg|
  cleanup.call()
  die.call(msg, 1)
}

// ── 1. download ──────────────────────────────────────────────────────────────
var pack = tmp + "/" + PACK_NAME
var staging = tmp + "/unpacked"

log.call("release " + version + (defaultMode ? "  (--default: hct + cybersec only)" : ""))
log.call("downloading " + url)

var downloaded = false
if (have.call("curl")) {
  downloaded = sh.call("curl -fsSL --retry 5 --retry-delay 3 --retry-connrefused " +
                       "--connect-timeout 30 -o " + sq.call(pack) + " " + sq.call(url))
} else if (have.call("wget")) {
  downloaded = sh.call("wget -q --tries=5 --waitretry=3 --timeout=30 -O " + sq.call(pack) + " " + sq.call(url))
} else {
  fail.call("neither curl nor wget is available in this environment")
}
if (!downloaded) {
  fail.call("download failed: " + url + " (no network / DNS in the chroot, or release " +
            version + " has no " + PACK_NAME + ")")
}

// ── 2. unpack to a staging directory ─────────────────────────────────────────
if (!sh.call("tar -tzf " + sq.call(pack) + " >/dev/null 2>&1")) {
  fail.call(PACK_NAME + " is not a valid gzip tarball")
}
if (!sh.call("mkdir -p " + sq.call(staging))) fail.call("cannot create " + staging)
if (!sh.call("tar -xzf " + sq.call(pack) + " -C " + sq.call(staging) + " --no-same-owner")) {
  fail.call("cannot unpack " + PACK_NAME)
}

// ── 3a. --default: only hct and cybersec -> /usr/bin ─────────────────────────
if (defaultMode) {
  if (!sh.call("mkdir -p " + sq.call(targetDir))) fail.call("cannot create " + targetDir)

  var installed = 0
  for (name in DEFAULT_FILES) {
    // the first regular file with that name, wherever it is in the archive
    var found = capture.call("find " + sq.call(staging) + " -type f -name " + sq.call(name) + " | head -n 1")
    if (found == "") {
      warn.call("'" + name + "' is not in " + PACK_NAME)
    } else {
      if (!sh.call("chmod a+x " + sq.call(found))) fail.call("chmod a+x failed for " + name)
      // `cp` onto a running binary fails with "Text file busy": copy beside it, then rename.
      var dest = targetDir + "/" + name
      var ok = sh.call("cp -f " + sq.call(found) + " " + sq.call(dest + ".new")) &&
               sh.call("chmod a+x " + sq.call(dest + ".new")) &&
               sh.call("mv -f " + sq.call(dest + ".new") + " " + sq.call(dest))
      if (!ok) {
        sh.call("rm -f " + sq.call(dest + ".new"))
        fail.call("cannot install " + name + " to " + targetDir)
      }
      log.call("installed " + dest)
      installed = installed + 1
    }
  }

  cleanup.call()
  if (installed == 0) die.call("none of: " + DEFAULT_FILES.join(", ") + " found in the archive", 1)
  log.call("done (%(installed)/%(DEFAULT_FILES.count))")
  quit.call(0)
}

// ── 3b. full install: everything -> /usr/local/bin ───────────────────────────
// chmod a+x on every unpacked file BEFORE it is placed in the target directory
if (!sh.call("chmod -R a+x " + sq.call(staging))) fail.call("chmod a+x failed")

// an archive packed as `pack/…` (one wrapper directory) is flattened one level
var root = staging
if (capture.call("ls -A " + sq.call(staging) + " | wc -l") == "1") {
  var only = capture.call("ls -A " + sq.call(staging))
  var path = sq.call(staging + "/" + only)
  if (sh.call("test -d " + path + " && test ! -L " + path)) root = staging + "/" + only
}

var count = Num.fromString(capture.call("ls -A " + sq.call(root) + " | wc -l"))
if (count == null || count == 0) fail.call(PACK_NAME + " is empty")

if (!sh.call("mkdir -p " + sq.call(targetDir))) fail.call("cannot create " + targetDir)
// "/." copies the content (dotfiles included); -f overwrites an older version of a tool
if (!sh.call("cp -rf " + sq.call(root) + "/. " + sq.call(targetDir) + "/")) {
  fail.call("cannot copy files to " + targetDir)
}

log.call("installed into " + targetDir + ":")
var listing = capture.call("cd " + sq.call(root) + " && find . -type f | sed 's|^\\./||' | sort")
for (line in listing.split("\n")) {
  if (line != "") log.call("  " + line)
}

cleanup.call()
log.call("done")
quit.call(0)

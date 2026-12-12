#!/usr/bin/env python3
"""pty tests for the companion: a fresh real bash/zsh per case. Run: python3 test/run_tests.py

A shell that is not on PATH is skipped. The companion must not rewrite '!' to '~'.
"""
import os, re, shutil, sys, tempfile, pexpect
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENV = dict(os.environ, PATH=f"{ROOT}/bin:{ROOT}/test:/usr/bin:/bin", XDG_CACHE_HOME=tempfile.mkdtemp(), TERM='xterm', HOME=tempfile.mkdtemp())
ANSI = re.compile(r'\x1b\[[0-9;?]*[a-zA-Z]|\x1b[=>]|\r')
results = []

def shell(kind, histexpand=True):
    if kind == 'bash':
        hx = 'set -o histexpand' if histexpand else 'set +o histexpand'
        p = pexpect.spawn('bash', ['--norc', '-i'], env=ENV, encoding='utf-8', timeout=6, dimensions=(40, 200))
        p.sendline(f"PS1='P> '; {hx}; source {ROOT}/shell/shell-companion.bash; sos_register demo")
    else:
        hx = 'setopt banghist' if histexpand else 'unsetopt banghist'
        open(ENV['HOME'] + '/.zshrc', 'w').write(
            f"PS1='P> '; setopt interactivecomments; {hx}; autoload -Uz compinit; compinit -u; source {ROOT}/shell/shell-companion.zsh; sos_register demo\n"
            "zstyle ':completion:*' list-rows-first true\n")
        p = pexpect.spawn('zsh', ['-i'], env=dict(ENV, ZDOTDIR=ENV['HOME']), encoding='utf-8', timeout=6, dimensions=(40, 200))
    p.expect('P> '); p.expect('P> ') if kind == 'bash' else None
    return p

def run(kind, keys, want, name, feature, settle=0.8, histexpand=True):
    p = shell(kind, histexpand)
    for k in keys:
        p.send(k)
    try:
        p.expect(pexpect.TIMEOUT, timeout=settle)
    except Exception: pass
    out = ANSI.sub('', p.before or '')
    raw = p.before or ''
    ok = want(out, raw)
    results.append((feature, kind, name, ok))
    if not ok or os.environ.get('V'): print(f'--- {kind} {name}\n{out[-1500:]!r}')
    p.close(force=True)

has = lambda *s: (lambda o, r: all(x in o for x in s))

def preserved(token):
    """The option word reached the tool unchanged, with a CH-28 warning and no tilde rewrite."""
    def check(o, r):
        return (f"ARGV ['install', '{token}']" in o and 'CH-28' in o
                and f"{token[:-1]} 2 or {token[:-1]} high" in o
                and f"{token[:-1]}~" not in o and 'not SOS certified' not in o)
    return check

def quoted_preserved(token):
    def check(o, r):
        return (f"ARGV ['install', '{token}']" in o and 'not SOS certified' not in o
                and '~' not in o.split("ARGV", 1)[-1])
    return check

available = [s for s in ('bash', 'zsh') if shutil.which(s)]
for s in ('bash', 'zsh'):
    if s not in available:
        print(f'SKIP {s}: not on PATH')

for sh in available:
    run(sh, ['demo install -force!\r'], preserved('-force!'), '-force!', 'enter')
    run(sh, ['demo install -clean!!\r'],
        lambda o, r: 'CH-28' in o and 'Level value:' in o and '-clean~~' not in o and 'not SOS certified' not in o,
        '-clean!! not rewritten', 'enter')
    run(sh, ['demo install -x-v-z!\r'], preserved('-x-v-z!'), '-x-v-z!', 'enter')
    run(sh, ["demo install '-force!'\r"], quoted_preserved('-force!'), 'single-quoted', 'enter')
    run(sh, ['demo install -force! # note!!\r'], preserved('-force!'), 'comment', 'enter')
    run(sh, ['demo install -force~\r'],
        lambda o, r: "ARGV ['install', '-force~']" in o and 'not SOS certified' not in o and 'fallback' not in o,
        'tilde is not a fallback', 'enter')
    run(sh, ['echo hi\recho !!\r'],
        lambda o, r: 'echo hi\nhi' in o and 'hi\n' in o and 'CH-28' not in o,
        '!! history ref', 'history')
    run(sh, ['echo a b\recho !$\r'],
        lambda o, r: 'b\n' in o and 'CH-28' not in o,
        '!$ history ref', 'history')
    if sh == 'bash':
        run(sh, ['demo install "-force!"\r'], quoted_preserved('-force!'), 'double-quoted', 'enter')
    # completion
    C = lambda n, keys, *w: run(sh, keys, has(*w), n, 'complete', 1.2)
    C('commands', ['demo \t\t'], 'install', 'encode')
    C('options', ['demo install -\t\t'], '-clean', '-npm', '-force')
    C('enum operand', ['demo encode -codec \t\t'], 'x264', 'av1')
    C('child after parent', ['demo encode -codec x264 --\t\t'], '--crf', '--preset')
    run(sh, ['demo encode --\t\t'], lambda o, r: '--crf' not in o.split('demo encode --', 1)[-1], 'no orphan child', 'complete', 1.2)
    C('depth 3', ['demo encode -codec x264 --preset slow ---\t'], '---tune')
    run(sh, ['demo install -clean\t\t'],
        lambda o, r: '-clean!' not in o and '-clean~' not in o,
        'no bang levels while history expands', 'complete', 1.2)
    run(sh, ['demo install -clean\t\t'],
        lambda o, r: '-clean!!' in o and '-clean~' not in o,
        'bang levels when history expansion is off', 'complete', 1.2, histexpand=False)
    run(sh, ['demo encode -output /etc/hostn\t'], lambda o, r: 'hostname' in o.replace('\x07', ''), 'path operand', 'complete', 1.2)
    hint_ok = lambda o, r: ('-clean 2:' in o and 'also remove installed files' in o
                            and '-clean high' in o and 'CH-28' in o and 'not decided' in o
                            and '-clean~~' not in o and '-clean!!' not in o)
    if sh == 'zsh':
        run(sh, ['demo install -f-stop -xvz -x-z'], lambda o, r: 'memo=sos' in r or '\x1b[4m' in r or '\x1b[31m' in r, 'underline illegal', 'highlight', 1.5)
        run(sh, ['demo install -clean'], hint_ok, 'hint points at CH-28', 'hint', 1.5)
        run(sh, ['demo install -clean!'],
            lambda o, r: '>-clean!' in o and 'CH-28' not in o and '-clean 2:' in o and '-clean~' not in o,
            'bang hint when history expansion is off', 'hint', 1.5, histexpand=False)
    else:
        run(sh, ['demo install -f-stop -x-dry-run -xvz -x-z --crf\r'], has('sos: -f-stop', 'sos: -x-dry-run', 'sos: -xvz', 'sos: --crf'), 'warn on Enter', 'highlight', 1.5)
        run(sh, ['demo install -x-z\r'], lambda o, r: 'sos:' not in o, 'no false positive -x-z', 'highlight', 1.5)
        run(sh, ['demo install -clean\x1bh'], hint_ok, 'Alt-h hint points at CH-28', 'hint', 1.5)
        run(sh, ['demo install -clean!\x1bh'],
            lambda o, r: '>-clean!' in o and 'CH-28' not in o and '-clean 2:' in o and '-clean~' not in o,
            'bang hint when history expansion is off', 'hint', 1.5, histexpand=False)

if not results:
    print('0 / 0 passed')
    sys.exit(1)
w = max(len(r[2]) for r in results)
for f, k, n, ok in results: print(f'{f:10} {k:5} {n:<{w}} {"PASS" if ok else "FAIL"}')
print(sum(bool(r[3]) for r in results), '/', len(results), 'passed')
sys.exit(0 if all(r[3] for r in results) else 1)

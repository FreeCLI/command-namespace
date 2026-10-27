#!/usr/bin/env python3
"""pty tests for the companion: a fresh real bash/zsh per case. Run: python3 test/run_tests.py"""
import os, re, sys, tempfile, pexpect
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENV = dict(os.environ, PATH=f"{ROOT}/bin:{ROOT}/test:/usr/bin:/bin", XDG_CACHE_HOME=tempfile.mkdtemp(), TERM='xterm', HOME=tempfile.mkdtemp())
ANSI = re.compile(r'\x1b\[[0-9;?]*[a-zA-Z]|\x1b[=>]|\r')
results = []

def shell(kind):
    if kind == 'bash':
        p = pexpect.spawn('bash', ['--norc', '-i'], env=ENV, encoding='utf-8', timeout=6, dimensions=(40, 200))
        p.sendline(f"PS1='P> '; set -o histexpand; source {ROOT}/shell/shell-companion.bash; oso_register demo")
    else:
        open(ENV['HOME'] + '/.zshrc', 'w').write(
            f"PS1='P> '; setopt interactivecomments; autoload -Uz compinit; compinit -u; source {ROOT}/shell/shell-companion.zsh; oso_register demo\n"
            "zstyle ':completion:*' list-rows-first true\n")
        p = pexpect.spawn('zsh', ['-i'], env=dict(ENV, ZDOTDIR=ENV['HOME']), encoding='utf-8', timeout=6, dimensions=(40, 200))
    p.expect('P> '); p.expect('P> ') if kind == 'bash' else None
    return p

def run(kind, keys, want, name, feature, settle=0.8):
    p = shell(kind)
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
lacks = lambda a, b: (lambda o, r: a in o and b not in o)

for sh in ('bash', 'zsh'):
    R = lambda n, line, *w: run(sh, [line + '\r'], has(*w), n, 'rewrite')
    R('-force!', 'demo install -force!', "ARGV ['install', '-force~']", 'not OSO certified')
    R('-clean!!', 'demo install -clean!!', "ARGV ['install', '-clean~~']")
    R('-x-v-z!', 'demo install -x-v-z!', "ARGV ['install', '-x-v-z~']")
    R('single-quoted', "demo install '-force!'", "ARGV ['install', '-force!']")
    R('comment', 'demo install -force! # note!!', "ARGV ['install', '-force~']")
    R('!! history ref', 'echo hi\recho !!', 'echo hi\nhi', 'hi\n')
    R('!$ history ref', 'echo a b\recho !$', 'b\n')
    if sh == 'bash':
        R('double-quoted', 'demo install "-force!"', "ARGV ['install', '-force!']")
    # completion
    C = lambda n, keys, *w: run(sh, keys, has(*w), n, 'complete', 1.2)
    C('commands', ['demo \t\t'], 'install', 'encode')
    C('options', ['demo install -\t\t'], '-clean', '-npm', '-force')
    C('enum operand', ['demo encode -codec \t\t'], 'x264', 'av1')
    C('child after parent', ['demo encode -codec x264 --\t\t'], '--crf', '--preset')
    run(sh, ['demo encode --\t\t'], lambda o, r: '--crf' not in o.split('demo encode --', 1)[-1], 'no orphan child', 'complete', 1.2)
    C('depth 3', ['demo encode -codec x264 --preset slow ---\t'], '---tune')
    C('levels shown as ~', ['demo install -clean\t\t'], '-clean~~')
    run(sh, ['demo encode -output /etc/hostn\t'], lambda o, r: 'hostname' in o.replace('\x07', ''), 'path operand', 'complete', 1.2)
    if sh == 'zsh':
        run(sh, ['demo install -f-stop -xvz -x-z'], lambda o, r: 'memo=oso' in r or '\x1b[4m' in r or '\x1b[31m' in r, 'underline illegal', 'highlight', 1.5)
        run(sh, ['demo install -clean!!'], has('>-clean~~', 'also remove installed files'), 'POSTDISPLAY hint', 'hint', 1.5)
    else:
        run(sh, ['demo install -f-stop -x-dry-run -xvz -x-z --crf\r'], has('oso: -f-stop', 'oso: -x-dry-run', 'oso: -xvz', 'oso: --crf'), 'warn on Enter', 'highlight', 1.5)
        run(sh, ['demo install -x-z\r'], lambda o, r: 'oso:' not in o, 'no false positive -x-z', 'highlight', 1.5)
        run(sh, ['demo install -clean~~\x1bh'], has('>-clean~~', 'also remove installed files'), 'Alt-h hint', 'hint', 1.5)

w = max(len(r[2]) for r in results)
for f, k, n, ok in results: print(f'{f:10} {k:5} {n:<{w}} {"PASS" if ok else "FAIL"}')
print(sum(r[3] for r in results), '/', len(results), 'passed')
sys.exit(0 if all(r[3] for r in results) else 1)

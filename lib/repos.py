"""Extend official Debian Trixie APT sources without touching third-party repositories."""
from pathlib import Path
import re
root = Path('/etc/apt')
components = ['main', 'contrib', 'non-free', 'non-free-firmware']
suites = {'trixie', 'trixie-updates', 'trixie-security', 'trixie-backports'}
seen = set()
def official(uri):
    return bool(re.match(r'https?://(?:deb\.debian\.org|security\.debian\.org|ftp(?:\.[a-z]+)?\.debian\.org)/', uri))
for f in [root/'sources.list', *sorted((root/'sources.list.d').glob('*.list'))]:
    if not f.exists() or f.is_symlink(): continue
    old = f.read_text()
    out = []
    for line in old.splitlines(keepends=True):
        m = re.match(r'^(\s*deb\s+(?:\[[^\]]+\]\s+)?)(\S+)\s+(\S+)\s+([^#\n]+)(.*)$', line.rstrip('\n'))
        if m and official(m[2]) and m[3] in suites:
            seen.add(m[3])
            line = f'{m[1]}{m[2]} {m[3]} ' + ' '.join(dict.fromkeys(m[4].split()+components)) + ' ' + m[5] + '\n'
        out.append(line)
    new = ''.join(out)
    if new != old: f.write_text(new)
dest = root/'sources.list.d/debian-setup.sources'
for f in sorted((root/'sources.list.d').glob('*.sources')):
    if f.is_symlink() or f == dest: continue
    old = f.read_text()
    parts = re.split(r'(\n[ \t]*\n)', old)
    for i in range(0, len(parts), 2):
        block = parts[i]
        fields = {k.lower():v.strip() for k,v in re.findall(r'^([\w-]+):[ \t]*([^\n]*)$',block,re.M)}
        ss = set(fields.get('suites','').split())
        uris = fields.get('uris','').split()
        if fields.get('enabled','yes').lower() == 'no' or 'deb' not in fields.get('types','').split(): continue
        if ss and ss <= suites and uris and all(map(official, uris)):
            seen.update(ss)
            c = 'Components: ' + ' '.join(dict.fromkeys(fields.get('components','').split()+components))
            if 'components' in fields: block = re.sub(r'^Components:.*$',c,block,flags=re.M|re.I)
            else: block = block.rstrip()+'\n'+c+'\n'
            parts[i] = block
    new = ''.join(parts)
    if new != old: f.write_text(new)
out = []
for s in sorted(suites-seen):
    uri = 'https://deb.debian.org/debian-security' if s.endswith('-security') else 'https://deb.debian.org/debian'
    out.append(f'Types: deb\nURIs: {uri}\nSuites: {s}\nComponents: {" ".join(components)}\nSigned-By: /usr/share/keyrings/debian-archive-keyring.gpg\n')
if out: dest.write_text('\n'.join(out))
elif dest.exists(): dest.unlink()

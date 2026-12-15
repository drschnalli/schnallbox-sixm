"""Public server directory and selection checks."""
import json, re, ipaddress, unicodedata, subprocess

def clean(s):
    return ''.join((c for c in str(s) if not unicodedata.category(c).startswith('C')))[:100]

def rows():
    data = subprocess.check_output(['/usr/bin/curl', '-qfsS', '--max-time', '10', '--max-filesize', '2097152', 'https://sixm-servers.vercel.app/api/servers'])
    result = {}
    for s in json.loads(data)['servers']:
        try:
            addr = s['join']
            (host, port) = addr.rsplit(':', 1)
            if not re.fullmatch('[0-9]{1,5}', port) or not 1024 <= int(port) <= 65535:
                continue
            try:
                ip = ipaddress.ip_address(host.strip('[]'))
                if not ip.is_global or ip.is_multicast or host not in (str(ip), '[' + str(ip) + ']'):
                    continue
            except ValueError:
                if not re.fullmatch('(?:[a-zA-Z0-9][a-zA-Z0-9-]{0,62}\\.)+[a-zA-Z]{2,30}', host) or host.lower().endswith(('.local', '.localhost')):
                    continue
            fp = s['fingerprint'].lower()
            if not re.fullmatch('[a-f0-9]{64}', fp):
                continue
            cap = int(s['max_players'])
            n = max(len(s.get('players', [])), int(s.get('player_count') or 0))
            if not 0 <= n <= 100000 or not 0 < cap <= 100000:
                continue
            tags = s.get('tags', [])
            reason = 'Protokoll' if s['version'] != 11 else 'Voll' if n >= cap else 'Fluxer nötig' if 'fluxer-required' in tags else ''
            mode = 'Story' if s['name'].lower().endswith('(story mode)') or ('story' in tags and (not s['name'].lower().endswith('(free roam)'))) else 'Free Roam' if 'freeroam' in tags else 'SixM'
            result[addr, fp, mode] = dict(id=addr, fp=fp, name=clean(s['name']) or addr, version='P' + str(int(s['version'])), players=n, capacity=cap, mode=mode, reason=reason)
        except (TypeError, ValueError, AttributeError, KeyError):
            continue
    return list(result.values())

def select(data, addr, fp):
    for x in data:
        if x['id'] == addr and x['fp'] == fp and (not x['reason']):
            return x
    raise SystemExit('Server, Belegung oder Zertifikat geändert. Liste aktualisieren.')
if __name__ == '__main__':
    print(json.dumps(rows()))

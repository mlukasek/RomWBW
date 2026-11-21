"""FTP to a Unicard mk3b: put / get / ls, standard library only.

The login (FTP_NAME, FTP_PASSWORD) is read from a copy of the card's /unicard/network.cfg and never printed.

    python mzdev/tools/ucftp.py [--host IP] [--cfg network.cfg] put LOCAL /REMOTE
    python mzdev/tools/ucftp.py ... get /REMOTE LOCAL
    python mzdev/tools/ucftp.py ... ls /DIR

Defaults: host from UC_HOST (192.168.2.110), cfg from UC_NETCFG
(..\\SD_mk3b_Martin_261121\\unicard\\network.cfg next to this repo).
The FTP of mk3b ignores the path of NLST, so ls does CWD first.
"""
import ftplib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DEF_CFG = os.path.join(os.path.dirname(ROOT), 'SD_mk3b_Martin_261121', 'unicard', 'network.cfg')


def login_from(cfg):
    vals = {}
    with open(cfg, encoding='latin-1') as f:
        for line in f:
            line = line.split('#', 1)[0]
            if '=' in line:
                k, v = line.split('=', 1)
                vals[k.strip().upper()] = v.strip()
    return vals.get('FTP_NAME', 'unicard'), vals.get('FTP_PASSWORD', '')


def main(argv):
    host = os.environ.get('UC_HOST', '192.168.2.110')
    cfg = os.environ.get('UC_NETCFG', DEF_CFG)
    while argv and argv[0].startswith('--'):
        if argv[0] == '--host':
            host = argv[1]
        elif argv[0] == '--cfg':
            cfg = argv[1]
        argv = argv[2:]
    user, pw = login_from(cfg)
    ftp = ftplib.FTP(host, timeout=60)
    ftp.login(user, pw)
    cmd = argv[0]
    if cmd == 'put':
        d, name = os.path.split(argv[2])
        ftp.cwd(d or '/')
        with open(argv[1], 'rb') as f:
            ftp.storbinary('STOR ' + name, f)
        print('put %s -> %s' % (argv[1], argv[2]))   # mk3b has no SIZE
    elif cmd == 'get':
        d, name = os.path.split(argv[1])
        ftp.cwd(d or '/')
        with open(argv[2], 'wb') as f:
            ftp.retrbinary('RETR ' + name, f.write)
        print('get %s -> %s' % (argv[1], argv[2]))
    elif cmd == 'ls':
        ftp.cwd(argv[1] if len(argv) > 1 else '/')
        print('\n'.join(ftp.nlst()))
    ftp.quit()


if __name__ == '__main__':
    main(sys.argv[1:])

"""Finalize an aligned CI APK using the owner's private, persistent signing identity."""
import argparse
from pathlib import Path
import subprocess

EXPECTED_CERT = '8e547534e450e0610784eda20dbdf422ff1840ab20205737b53130265a56331b'
p = argparse.ArgumentParser()
p.add_argument('--input', required=True)
p.add_argument('--signer', required=True)
p.add_argument('--private-dir', required=True)
p.add_argument('--output', required=True)
a = p.parse_args()
private = Path(a.private_dir)
assert (private / 'certificate-sha256.txt').read_text().strip() == EXPECTED_CERT
args = ['java', '-jar', a.signer, 'sign', '--ks', str(private / 'l200-personal.p12'),
        '--ks-key-alias', 'l200', '--ks-pass', 'file:' + str(private / 'store-password.txt'),
        '--key-pass', 'file:' + str(private / 'store-password.txt'), '--out', a.output, a.input]
subprocess.run(args, check=True, capture_output=True)
r = subprocess.run(['java', '-jar', a.signer, 'verify', '--verbose', '--print-certs', a.output],
                   check=True, capture_output=True, text=True)
assert 'certificate SHA-256 digest: ' + EXPECTED_CERT in r.stdout
print(r.stdout)

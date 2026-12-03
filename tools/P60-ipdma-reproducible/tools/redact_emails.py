"""Deterministic redaction of e-mail-shaped strings from a page snapshot.

python -I tools/redact_emails.py SOURCE.html OUT.html

The validated web page vendors third-party libraries whose licence banners carry
contributor e-mail addresses (and one UI placeholder address).  The archive holds no
e-mail addresses, so each match of EMAIL below is replaced by the fixed text
"[email removed]".  All matches sit in comments or in a placeholder attribute, so no
executed statement changes; the source SHA-256 and the redacted SHA-256 are both
recorded in app/SOURCE_SHA256 so the snapshot can be re-derived from the pinned commit.
"""
import re
import sys

EMAIL = re.compile(rb'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}')

src, out = sys.argv[1], sys.argv[2]
data = open(src, 'rb').read()
new, n = EMAIL.subn(b'[email removed]', data)
open(out, 'wb').write(new)
print('redacted %d e-mail-shaped strings' % n)

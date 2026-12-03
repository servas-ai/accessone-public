# Third-party notices

The public `access` distribution contains compiled CLI binaries. This document
retains relevant public-origin notices from the product's provenance record.
It excludes private design and server deployment references. Source code,
server web assets, development fixtures and test executables are not distributed
in this public repository.

## synclog.in and release implementation

Original synclog.in CLI and SDK implementation is authored for servas.ai under
Apache-2.0. The Apache-2.0 text is retained at [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt).
The updater follows the existing servas.ai CLI distribution design: signed
SHA-256 checksums, an Ed25519 verification key, PKCE update login and atomic
binary replacement. Public distribution terms for the compiled product are in
[LICENSE](LICENSE); those terms do not remove applicable third-party rights.

## Go components

The product's direct Go dependency provenance includes the following components.
A given CLI build may link only a subset; exact linked module versions can be
inspected through Go build metadata in the published binary. Retained license
texts apply wherever the relevant component is included.

| Component | Public origin | License | Notice |
| --- | --- | --- | --- |
| Go standard library and toolchain | https://go.dev/ | BSD-3-Clause | [Go license](licenses/Go-BSD-3-Clause.txt) |
| lib/pq v1.12.3 | https://github.com/lib/pq | MIT | [lib/pq license](licenses/libpq-MIT.txt) |
| ULID v2.1.1 | https://github.com/oklog/ulid | Apache-2.0 | [ULID license](licenses/ulid-Apache-2.0.txt) |
| jsonschema v5.3.1 | https://github.com/santhosh-tekuri/jsonschema | Apache-2.0 | [jsonschema license](licenses/jsonschema-Apache-2.0.txt) |

The human/agent login flows implement the documented OAuth/OIDC standards;
protocol references do not imply copied upstream runtime implementations.
Ed25519 signing and verification, SHA-256 and HTTPS use the Go standard library.
No signing private key is included.

## Documentation and marks

Documentation, examples and agent skills in this repository are provided for
using synclog.in under the permissions in LICENSE. Product and vendor names
remain trademarks of their respective owners. Their appearance does not imply
partnership or endorsement.

The cover uses authentic servas.ai brand assets and separately typeset Aspekta
lettering. Generated artwork, brand source revision, prompt, actual dimensions
and image hashes are recorded in assets/cover-provenance.json. AI-agent emblems
are illustrative and imply no vendor endorsement.

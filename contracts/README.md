# Contracts with Vivarium

Vivarium Reader's copy of the messages it exchanges with Vivarium on the web. The files are
the web app's (`BookMaster/contracts/`, its repository); a change is made there first and copied
here byte for byte. With both repos checked out side by side, the web app's
tests check the copies match.

| File          | What                                                                                      |
| ------------- | ----------------------------------------------------------------------------------------- |
| `covers.json` | `POST /api/vivarium/cover`, its answer, a shelf row's cover, and the cover rule's cases |

`covers.json` is also the rule itself, as cases: which cover a book wears when
both apps set one (`beats`) and what Vivarium Reader does with its own cover and
Vivarium's (`moves`). `Vivarium/Library/CoverRule.swift` runs every
case in the Linux checks (`Checks/bookmaster/run.sh data`), as the web app's
`shared/covers.ts` does in its tests.

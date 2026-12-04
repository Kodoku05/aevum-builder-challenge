# Third-party notices

- **Aevum Starter Kit** (QDay / PQA Labs) — MIT License.
  https://github.com/qday-io/aevum-starter-kit
  This project follows the kit's network configuration (Shanghai EVM, legacy
  transactions, fork-test pattern against the real tUSD8) and its `foundry.toml`
  layout. No kit source files are copied verbatim; `PayeeGuard` is original code
  written for this challenge.
- **OpenZeppelin Contracts** — MIT License. Used via git submodule
  (`contracts/lib/openzeppelin-contracts`): `IERC20`, `SafeERC20`, `ERC20` (tests).
- **forge-std** — MIT / Apache-2.0. Used via git submodule
  (`contracts/lib/forge-std`) for tests and deploy scripting.

# Sepolia deployment with a pool you manage

A standalone protocol (hub and spoke on one chain, no adapters) with one pool: an async ERC-7540 vault over a
mock USDC, whose share token anyone not frozen can hold. One key does everything: the signer is the namespace,
the executor, the protocol safe, the ops safe and the pool manager.

Everything goes through `forge.sh`, which reads `.env` (`ALCHEMY_API_KEY`, `ETHERSCAN_API_KEY`, `PRIVATE_KEY`)
and the records in `deployments/` (what each step deployed, read by the next). It signs every run with `.env`'s
`PRIVATE_KEY`, and `.env` wins over an exported variable, so acting as another account means editing `.env`.

| Setting | Default | |
|---|---|---|
| `RPC` | `sepolia` | foundry.toml alias, or a url |
| `DEPLOYMENT_ID` | `nico2` | isolates the addresses; a new id is a new protocol |
| `FORGE_ARGS` | `--skip-simulation` | see Gas |
| `MAX_FEE_WEI` | `2000000000` | fee cap, see Gas |


## Order

1. `Launch.s.sol:Launch --sig 'commit()'`, then `--sig 'deploy()'`: the gated deployment, as two runs.
   The signer becomes the protocol safe and the ops safe, which a wrong signer makes unrecoverable.
2. `DeployUSDC.s.sol:DeployUSDC`: once. `deployments/sepolia-usdc.json` keeps the address and a rerun skips it while
   there is code there. `MockUSDC.faucet(to, amount)` mints to anyone.
3. `PoolSetup.s.sol:PoolSetup --sig 'createPool()'`: pool, share class, `FreezeOnly` hook, USDC asset priced 1:1,
   async vault, share price 1, the signer as the pool manager.

## Investing

`VaultInvestor` is the vault's controller and owner, so its owner only calls it. Deploy it with the `.env` key's
address as `<owner>`, since that is the key `forge.sh` signs with:

```
Investor.s.sol:Investor --sig 'deploy(address)' <owner>
Investor.s.sol:Investor --sig 'fund(address,uint256)' <investor> <usdc, 6 decimals>     # anyone
Investor.s.sol:Investor --sig 'requestDeposit(address,uint256)' <investor> <assets>     # owner
ManagerActions.s.sol:ManagerActions --sig 'approveDeposits(uint128)' <assets>           # pool manager
ManagerActions.s.sol:ManagerActions --sig 'issueShares()'                               # pool manager
ManagerActions.s.sol:ManagerActions --sig 'notifyDeposit(address)' <investor>           # anyone
Investor.s.sol:Investor --sig 'claimDeposit(address)' <investor>                        # owner
Investor.s.sol:Investor --sig 'requestRedeem(address,uint256)' <investor> <shares>      # owner, 18 decimals
ManagerActions.s.sol:ManagerActions --sig 'approveRedeems(uint128)' <shares>            # pool manager
ManagerActions.s.sol:ManagerActions --sig 'revokeShares()'                              # pool manager
ManagerActions.s.sol:ManagerActions --sig 'notifyRedeem(address)' <investor>            # anyone
Investor.s.sol:Investor --sig 'claimRedeem(address)' <investor>                         # owner
```

Run each as `script/sepolia/forge.sh script/sepolia/<File>:<Contract> --sig '...' args`. Approve the amount the
investor requested: the epoch's approval is for what is pending, in assets for a deposit and in shares for a
redeem. Approvals, issuance and revocation each cover the current epoch, so run them in order.

## Gas and the RPC

Sepolia prices state creation above what forge 1.5's local EVM models (a commit forge simulated at 1.5M gas
needed 6.5M), so a gas limit taken from the local simulation runs out on chain. `forge.sh` therefore passes
`--skip-simulation`, which leaves each transaction to the RPC's own estimate. For a local anvil fork, where the
local EVM is the chain, run with `FORGE_ARGS=""`.

Forge fixes the fee cap once, at the start of a run, so a long run can see the base fee rise above it and stop
("max fee per gas less than block base fee"). `forge.sh` passes a cap far above the base fee, and only base fee plus
tip is ever paid. If a run still stops partway, continue it with `FORGE_ARGS="--skip-simulation --resume"` and
do not run the script again: that would repeat what landed.

The RPC also resets requests, mostly the first of a fresh process. `forge.sh` runs a failed script again only when
the signer's nonce has not moved, so it never repeats a transaction that landed.

`forge.sh` sets `RES_OPTIONS` (a 1 s DNS timeout, more attempts) unless it is already set: the machine these scripts
were run from loses about a quarter of its DNS queries, and glibc's default 5 s wait on each dominated a step.

## Deployed: Sepolia, deployment id `nico2`

Admin, namespace, executor, protocol safe, ops safe, pool manager and the mock USDC's ward are all
`0xc84Fb6112cC572c5310C86ffDfDb762F2083B51d`. The records are in `deployments/sepolia-nico2/`; the protocol's 55
contracts are in `protocol.json`.


## Things that went wrong, and why the scripts look the way they do

- A gas limit taken from forge's local simulation ran out on chain; see Gas above.
- `deployments/` is written before the broadcast lands, so a run that fails before sending leaves a record of
  something that does not exist yet. `DeployUSDC` checks for code at the recorded address; the others overwrite
  their record on the next run.
- `eth_getLogs` is capped at 10 blocks on the RPC's free tier and answers with an error, which a script that
  swallows it reads as "no events". Read events from a transaction's receipt instead.

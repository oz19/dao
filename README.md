# Decentralized Autonomous Organization

A DAO where token holders propose, vote on and execute payments from a shared treasury. Voting power comes from an ERC20 token with on-chain vote snapshots, and the treasury pays out in ETH or any ERC20 token.

This project is part of a blockchain course and is meant for learning, not for production use.

## Contracts

### `Dao.sol`

| Function | Description |
|---|---|
| `createProposal(description, recipient, amount, token)` | Creates a payment proposal and opens voting. Requires `proposalThreshold` votes. |
| `vote(proposalId, support)` | Votes for or against with the voting power held at the proposal snapshot. One vote per address. |
| `cancelProposal(proposalId)` | Cancels a proposal that has not been executed. Proposer or owner only. |
| `executeProposal(proposalId)` | Pays an approved proposal once voting has ended. Callable by anyone. |

### `DaoGovernanceToken.sol`

| Function | Description |
|---|---|
| `delegate(delegatee)` | Assigns the caller's voting power to an address. Inherited from `ERC20Votes`. |
| `getVotingPower(account)` | Returns the current voting power of an account. |
| `mint(to, amount)` | Mints tokens. Owner only. |
| `burn(amount)` | Burns tokens from the caller's balance. |

### `DaoTreasury.sol`

The zero address represents ETH wherever a token address is expected.

| Function | Description |
|---|---|
| `setDao(dao)` | Sets the DAO allowed to spend the funds. Owner only. |
| `fundTreasuryWithEth()` | Deposits ETH. Plain ETH transfers are also accepted. |
| `fundTreasuryWithToken(token, amount)` | Deposits ERC20 tokens. Requires prior approval. |
| `approveProposal(proposalId)` | Marks a proposal as approved. DAO only. |
| `spendFunds(proposalId, recipient, amount, token)` | Pays an approved proposal once. DAO only. |
| `emergencyWithdraw(token, amount, recipient)` | Withdraws funds without a vote. Owner only. |

## Voting power

Tokens carry no votes until their holder delegates them. To vote with your own tokens, delegate to yourself:

```solidity
token.delegate(msg.sender);
```

Delegating moves votes, not tokens, and always applies to the whole balance.

Each proposal reads votes at `startTime - 1`, one second before it was created. You must therefore hold and delegate your tokens **before** the proposal exists. Tokens received later do not count for it.

A proposal passes when both conditions are met:

```
forVotes + againstVotes >= quorumVotes
forVotes > againstVotes
```

## Proposal flow

```
Holder                        Dao                         DaoTreasury
 │                             │                               │
 │── createProposal(...) ─────>│ check votes at now - 1        │
 │── vote(id, support) ───────>│ add votes at startTime - 1    │
 │                             │                               │
 │   ... votingPeriod ...      │                               │
 │                             │                               │
 │── executeProposal(id) ─────>│ check quorum and majority     │
 │                             │── approveProposal(id) ───────>│
 │                             │── spendFunds(id, ...) ───────>│
 │                             │                               │── pays recipient
```

## Deployment order

The DAO and the treasury reference each other, so the treasury is linked last:

1. Deploy `DaoGovernanceToken`.
2. Deploy `DaoTreasury` with the zero address as its DAO.
3. Deploy `Dao` with the token and treasury addresses.
4. Call `treasury.setDao(dao)`.

## Security notes

- **Double voting and flash loans**: votes come from a past snapshot, so transferred or borrowed tokens cannot be used to vote again.
- **Reentrancy**: proposals are marked as executed before any funds are sent.
- **Non-standard tokens**: `SafeERC20` supports tokens that return no value, such as USDT.
- **Replacing the DAO**: the treasury tracks proposals by DAO address and identifier, so a new DAO can start again from zero.

Known limitations, kept for simplicity:

- **Trusted owners**: the treasury owner can withdraw all funds or replace the DAO, the token owner can mint without limit, and the DAO owner can cancel any proposal that has not been executed.
- **No timelock**: an approved proposal can be executed as soon as voting ends.
- **No expiry**: an approved proposal can be executed at any later time.
- **Fixed quorum**: `quorumVotes` is an absolute amount and does not follow changes in the token supply.

## Usage

```shell
git submodule update --init --recursive
forge build
forge test
forge coverage
```

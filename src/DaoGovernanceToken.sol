// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "lib/openzeppelin-contracts/contracts/token/ERC20/extensions/ERC20Votes.sol";
import "lib/openzeppelin-contracts/contracts/utils/cryptography/EIP712.sol";
import "lib/openzeppelin-contracts/contracts/access/Ownable.sol";


/**
 * @title DaoGovernanceToken
 * @notice ERC20 token whose holders vote in the DAO.
 * @dev Built on OpenZeppelin `ERC20Votes`. Delegating moves voting power, never tokens.
 *      Balances carry no votes until their holder calls `delegate`, even to itself.
 */
contract DaoGovernanceToken is ERC20Votes, Ownable {

    /**
     * @notice Deploys the token and mints the initial supply to the deployer.
     * @param name Token name, also used as the EIP-712 domain name for delegation by signature.
     * @param symbol Token symbol.
     * @param initialSupply Amount minted to the deployer, in the smallest unit.
     */
    constructor(
        string memory name,
        string memory symbol,
        uint256 initialSupply
    ) ERC20(name, symbol) EIP712(name, "1") Ownable(msg.sender) {
        _mint(msg.sender, initialSupply);
    }

    /**
     * @notice Returns the current voting power of an account.
     * @dev Adds up the balances of everyone who delegated to it, including itself.
     * @param account Address to query.
     * @return Current voting power.
     */
    function getVotingPower(address account) external view returns(uint256) {
        return getVotes(account);
    }

    /**
     * @notice Mints new tokens. Owner only.
     * @param to Address receiving the tokens.
     * @param amount Amount to mint.
     */
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }

    /**
     * @notice Burns tokens from the caller's balance.
     * @param amount Amount to burn.
     */
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }

    /**
     * @notice Returns the current timepoint used to index vote checkpoints.
     * @dev Uses timestamps instead of block numbers, matching the time units of the DAO.
     * @return Current block timestamp.
     */
    function clock() public view override returns(uint48) {
        return uint48(block.timestamp);
    }

    /**
     * @notice Describes the clock, as defined by ERC-6372.
     * @return Machine-readable description of the clock.
     */
    function CLOCK_MODE() public pure override returns(string memory) {
        return "mode=timestamp";
    }

}

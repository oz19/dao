// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "lib/openzeppelin-contracts/contracts/token/ERC20/extensions/ERC20Votes.sol";
import "lib/openzeppelin-contracts/contracts/utils/cryptography/EIP712.sol";
import "lib/openzeppelin-contracts/contracts/access/Ownable.sol";


contract DaoGovernanceToken is ERC20Votes, Ownable {

    constructor(
        string memory name,
        string memory symbol,
        uint256 initialSupply
    ) ERC20(name, symbol) EIP712(name, "1") Ownable(msg.sender) {
        _mint(msg.sender, initialSupply);
    }

    /**
     * @notice Current voting power of an account: the balances of everyone who delegated to it.
     * @dev Holders must call `delegate(self)` to activate the voting power of their own balance.
     */
    function getVotingPower(address account) external view returns(uint256) {
        return getVotes(account);
    }

    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }

    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }

    /**
     * @dev Checkpoints are indexed by timestamp, matching the time units used by the DAO.
     */
    function clock() public view override returns(uint48) {
        return uint48(block.timestamp);
    }

    /**
     * @dev ERC-6372 description of the clock.
     */
    function CLOCK_MODE() public pure override returns(string memory) {
        return "mode=timestamp";
    }

}

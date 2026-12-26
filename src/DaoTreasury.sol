// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";
import "lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import "src/Dao.sol";


contract DaoTreasury is Ownable {

    using SafeERC20 for IERC20;

    Dao public dao;

    /**
     * @dev Keyed by DAO address first, because every DAO numbers its proposals from zero.
     */
    mapping(address => mapping(uint256 => bool)) public approvedProposals;
    mapping(address => mapping(uint256 => bool)) public executedProposals;

    event ProposalApproved(uint256 indexed proposalId);
    event FundsSpent(uint256 indexed proposalId, address indexed recipient, uint256 amount, address token);
    event TreasuryFunded(address indexed sender, uint256 amount);
    event EmergencyWithdrawal(address indexed recipient, uint256 amount, address token);
    event DaoSet(address indexed dao);

    constructor(address _daoAddr) Ownable(msg.sender) {
        dao = Dao(_daoAddr);
    }

    function setDao(address _daoAddr) external onlyOwner {
        require(_daoAddr != address(0), "Invalid DAO address");
        dao = Dao(_daoAddr);
        emit DaoSet(_daoAddr);
    }

    function fundTreasuryWithEth() external payable {
        require(msg.value > 0, "Must fund ETH");
        emit TreasuryFunded(msg.sender, msg.value);
    }

    function fundTreasuryWithToken(address token, uint256 amount) external {
        require(token != address(0), "Invalid token address");
        require(amount > 0, "Amount must be greater than zero");

        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);

        emit TreasuryFunded(msg.sender, amount);
    }

    // This function allows the contract to receive ETH
    receive() external payable {
        emit TreasuryFunded(msg.sender, msg.value);
    }

    function emergencyWithdraw(address token, uint256 amount, address recipient) external onlyOwner {
        require(recipient != address(0), "Invalid recipient address");
        require(amount > 0, "Amount must be greater than zero");

        if (token == address(0)) {  // Withdraw ETH
            require(address(this).balance >= amount, "Insufficient ETH balance");
            (bool success,) = recipient.call{value: amount}("");
            require(success, "ETH withdrawal failed");

        } else {
            IERC20 tokenContract = IERC20(token);
            require(tokenContract.balanceOf(address(this)) >= amount, "Insufficient token balance");
            tokenContract.safeTransfer(recipient, amount);
        }

        emit EmergencyWithdrawal(recipient, amount, token);
    }

    function approveProposal(uint256 proposalId) external {
        require(msg.sender == address(dao), "Only DAO can approve proposals");
        require(!approvedProposals[msg.sender][proposalId], "Proposal already approved");

        approvedProposals[msg.sender][proposalId] = true;
        emit ProposalApproved(proposalId);
    }

    function spendFunds(
        uint256 proposalId,
        address recipient,
        uint256 amount,
        address token
    ) external {
        require(msg.sender == address(dao), "Only DAO can spend funds");
        require(approvedProposals[msg.sender][proposalId], "Proposal is not approved");
        require(!executedProposals[msg.sender][proposalId], "Proposal already executed");
        require(recipient != address(0), "Invalid recipient");
        require(amount > 0, "Amount must be greater than zero");

        executedProposals[msg.sender][proposalId] = true;

        if (token == address(0)) {
            require(address(this).balance >= amount, "Insufficient ETH balance");
            (bool success,) = recipient.call{value: amount}("");
            require(success, "Transfer failed");
        } else {
            IERC20 tokenContract = IERC20(token);
            require(tokenContract.balanceOf(address(this)) >= amount, "Insufficient token balance");
            tokenContract.safeTransfer(recipient, amount);
        }

        emit FundsSpent(proposalId, recipient, amount, token);
    }
}

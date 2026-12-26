// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";
import "lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import "src/Dao.sol";


/**
 * @title DaoTreasury
 * @notice Holds ETH and ERC20 tokens and pays the proposals approved by the DAO.
 * @dev The zero address represents ETH wherever a token address is expected.
 */
contract DaoTreasury is Ownable {

    using SafeERC20 for IERC20;

    /**
     * @notice DAO allowed to approve proposals and spend funds.
     */
    Dao public dao;

    /**
     * @notice Approved proposals by DAO address and proposal identifier.
     * @dev Keyed by DAO first, because every DAO numbers its proposals from zero.
     */
    mapping(address => mapping(uint256 => bool)) public approvedProposals;

    /**
     * @notice Paid proposals by DAO address and proposal identifier.
     */
    mapping(address => mapping(uint256 => bool)) public executedProposals;

    /**
     * @notice Emitted when the DAO approves a proposal.
     * @param proposalId Proposal identifier.
     */
    event ProposalApproved(uint256 indexed proposalId);

    /**
     * @notice Emitted when a proposal is paid.
     * @param proposalId Proposal identifier.
     * @param recipient Address that received the funds.
     * @param amount Amount sent.
     * @param token ERC20 token address, or the zero address for ETH.
     */
    event FundsSpent(uint256 indexed proposalId, address indexed recipient, uint256 amount, address token);

    /**
     * @notice Emitted when the treasury receives ETH or tokens.
     * @param sender Address that sent the funds.
     * @param amount Amount sent.
     */
    event TreasuryFunded(address indexed sender, uint256 amount);

    /**
     * @notice Emitted when the owner withdraws funds without a vote.
     * @param recipient Address that received the funds.
     * @param amount Amount sent.
     * @param token ERC20 token address, or the zero address for ETH.
     */
    event EmergencyWithdrawal(address indexed recipient, uint256 amount, address token);

    /**
     * @notice Emitted when the DAO address changes.
     * @param dao New DAO address.
     */
    event DaoSet(address indexed dao);

    /**
     * @notice Deploys the treasury.
     * @param _daoAddr DAO address. Can be zero, since the DAO needs the treasury address first.
     */
    constructor(address _daoAddr) Ownable(msg.sender) {
        dao = Dao(_daoAddr);
    }

    /**
     * @notice Sets the DAO allowed to spend the funds. Owner only.
     * @param _daoAddr New DAO address.
     */
    function setDao(address _daoAddr) external onlyOwner {
        require(_daoAddr != address(0), "Invalid DAO address");
        dao = Dao(_daoAddr);
        emit DaoSet(_daoAddr);
    }

    /**
     * @notice Deposits the ETH sent with the call.
     */
    function fundTreasuryWithEth() external payable {
        require(msg.value > 0, "Must fund ETH");
        emit TreasuryFunded(msg.sender, msg.value);
    }

    /**
     * @notice Deposits ERC20 tokens. The caller must approve this contract first.
     * @param token ERC20 token address.
     * @param amount Amount to deposit.
     */
    function fundTreasuryWithToken(address token, uint256 amount) external {
        require(token != address(0), "Invalid token address");
        require(amount > 0, "Amount must be greater than zero");

        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);

        emit TreasuryFunded(msg.sender, amount);
    }

    /**
     * @notice Accepts plain ETH transfers.
     */
    receive() external payable {
        emit TreasuryFunded(msg.sender, msg.value);
    }

    /**
     * @notice Withdraws funds without a vote. Owner only.
     * @param token ERC20 token address, or the zero address for ETH.
     * @param amount Amount to withdraw.
     * @param recipient Address receiving the funds.
     */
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

    /**
     * @notice Marks a proposal as approved. DAO only.
     * @param proposalId Proposal identifier.
     */
    function approveProposal(uint256 proposalId) external {
        require(msg.sender == address(dao), "Only DAO can approve proposals");
        require(!approvedProposals[msg.sender][proposalId], "Proposal already approved");

        approvedProposals[msg.sender][proposalId] = true;
        emit ProposalApproved(proposalId);
    }

    /**
     * @notice Pays an approved proposal once. DAO only.
     * @dev The proposal is marked as executed before sending the funds, which prevents reentrancy.
     * @param proposalId Proposal identifier.
     * @param recipient Address receiving the funds.
     * @param amount Amount to send.
     * @param token ERC20 token address, or the zero address for ETH.
     */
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

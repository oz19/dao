// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;


import "lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import "./DaoGovernanceToken.sol";


/**
 * @title IDaoTreasury
 * @notice Treasury functions the DAO needs to execute a proposal.
 */
interface IDaoTreasury {
    /**
     * @notice Marks a proposal of the calling DAO as approved.
     * @param proposalId Proposal identifier.
     */
    function approveProposal(uint256 proposalId) external;

    /**
     * @notice Pays the recipient of an approved proposal.
     * @param proposalId Proposal identifier.
     * @param recipient Address receiving the funds.
     * @param amount Amount to send.
     * @param token ERC20 token address, or the zero address for ETH.
     */
    function spendFunds(uint256 proposalId, address recipient, uint256 amount, address token) external;
}


/**
 * @title Dao
 * @notice Token holders propose, vote on and execute payments from a shared treasury.
 * @dev Votes are read from a snapshot taken one second before the proposal was created, so
 *      every vote is counted once even if the tokens change hands during the voting period.
 */
contract Dao is Ownable {

    /**
     * @notice Token that provides the voting power.
     */
    DaoGovernanceToken public governanceToken;

    /**
     * @notice Treasury that holds the funds and pays approved proposals.
     */
    IDaoTreasury public treasury;

    /**
     * @notice State of a payment proposal.
     * @param id Proposal identifier.
     * @param proposer Address that created the proposal.
     * @param description Human-readable description.
     * @param forVotes Voting power in favour.
     * @param againstVotes Voting power against.
     * @param startTime Creation timestamp. Votes are read at `startTime - 1`.
     * @param endTime Timestamp from which voting is closed and execution is possible.
     * @param executed Whether the payment was made.
     * @param cancelled Whether the proposal was cancelled.
     * @param recipient Address that receives the payment.
     * @param amount Amount to pay.
     * @param token ERC20 token to pay with, or the zero address for ETH.
     * @param hasVoted Whether an address has already voted.
     * @param votedFor Side chosen by each voter. Only meaningful if `hasVoted` is true.
     */
    struct Proposal {
        uint256 id;
        address proposer;
        string description;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 startTime;
        uint256 endTime;
        bool executed;
        bool cancelled;
        address recipient;
        uint256 amount;
        address token;
        mapping(address => bool) hasVoted;
        mapping(address => bool) votedFor;
    }

    /**
     * @notice Minimum voting power needed to create a proposal.
     */
    uint256 public proposalThreshold;

    /**
     * @notice Duration of the voting period, in seconds.
     */
    uint256 public votingPeriod;

    /**
     * @notice Minimum total voting power, for plus against, for a vote to be valid.
     */
    uint256 public quorumVotes;

    /**
     * @notice Number of proposals created. Also the identifier of the next one.
     */
    uint256 public proposalCount;

    /**
     * @notice Proposals by identifier.
     */
    mapping(uint256 => Proposal) public proposals;

    /**
     * @notice Emitted when a proposal is created.
     * @param proposalId Proposal identifier.
     * @param proposer Address that created it.
     * @param description Human-readable description.
     * @param recipient Address that would receive the payment.
     * @param amount Amount to pay.
     * @param token ERC20 token address, or the zero address for ETH.
     * @param startTime Start of the voting period.
     * @param endTime End of the voting period.
     */
    event ProposalCreated(uint256 indexed proposalId, address indexed proposer, string description, address recipient, uint256 amount, address token, uint256 startTime, uint256 endTime);

    /**
     * @notice Emitted when a vote is cast.
     * @param proposalId Proposal identifier.
     * @param voter Address that voted.
     * @param support True if in favour, false if against.
     * @param votes Voting power applied.
     */
    event Voted(uint256 indexed proposalId, address indexed voter, bool support, uint256 votes);

    /**
     * @notice Emitted when a proposal is executed and paid.
     * @param proposalId Proposal identifier.
     */
    event ProposalExecuted(uint256 indexed proposalId);

    /**
     * @notice Emitted when a proposal is cancelled.
     * @param proposalId Proposal identifier.
     */
    event ProposalCancelled(uint256 indexed proposalId);

    /**
     * @notice Emitted when the voting configuration is set.
     * @param proposalThreshold Minimum voting power needed to propose.
     * @param votingPeriod Voting duration, in seconds.
     * @param quorumVotes Minimum total voting power for a valid vote.
     */
    event ConfigUpdated(uint256 proposalThreshold, uint256 votingPeriod, uint256 quorumVotes);
    
    /**
     * @notice Deploys the DAO with a fixed voting configuration.
     * @dev The treasury owner must then call `setDao` so this contract can spend its funds.
     * @param _governanceTokenAddr Governance token address.
     * @param _treasury Treasury address.
     * @param _proposalThreshold Minimum voting power needed to propose. Can be zero.
     * @param _votingPeriod Voting duration, in seconds. Must be greater than zero.
     * @param _quorumVotes Minimum total voting power for a valid vote. Must be greater than zero.
     */
    constructor(
        address _governanceTokenAddr,
        address _treasury,
        uint256 _proposalThreshold,
        uint256 _votingPeriod,
        uint256 _quorumVotes
    ) Ownable(msg.sender) {
        require(_governanceTokenAddr != address(0), "Invalid governance token address");
        require(_treasury != address(0), "Invalid treasury address");
        require(_votingPeriod > 0, "Voting period must be greater than zero");
        require(_quorumVotes > 0, "Quorum must be greater than zero");

        governanceToken = DaoGovernanceToken(_governanceTokenAddr);
        treasury = IDaoTreasury(_treasury);
        proposalThreshold = _proposalThreshold;
        votingPeriod = _votingPeriod;
        quorumVotes = _quorumVotes;

        emit ConfigUpdated(_proposalThreshold, _votingPeriod, _quorumVotes);
    }

    /**
     * @notice Creates a payment proposal and opens its voting period immediately.
     * @param description Human-readable description. Cannot be empty.
     * @param recipient Address that would receive the payment.
     * @param amount Amount to pay.
     * @param token ERC20 token address, or the zero address for ETH.
     * @return proposalId Identifier of the new proposal.
     */
    function createProposal(
        string memory description,
        address recipient,
        uint256 amount,
        address token
    ) external returns(uint256 proposalId) {
        // Use the previous timestamp: it is already final, so tokens borrowed in this transaction do not count
        require(
            governanceToken.getPastVotes(msg.sender, block.timestamp - 1) >= proposalThreshold,
            "Insufficient voting power to create proposals"
        );
        require(bytes(description).length > 0, "Description cannot be empty");
        require(recipient != address(0), "Invalid recipient address");
        require(amount > 0, "Amount must be greater than zero");

        proposalId = proposalCount++;
        Proposal storage proposal = proposals[proposalId];

        proposal.id = proposalId;
        proposal.proposer = msg.sender;
        proposal.description = description;
        proposal.recipient = recipient;
        proposal.amount = amount;
        proposal.token = token;
        proposal.startTime = block.timestamp;
        proposal.endTime = block.timestamp + votingPeriod;
        proposal.executed = false;
        proposal.cancelled = false;

        emit ProposalCreated(proposalId, msg.sender, description, proposal.recipient, proposal.amount, proposal.token, proposal.startTime, proposal.endTime);
    }

    /**
     * @notice Votes on a proposal with all the voting power held at its snapshot.
     * @dev Each address votes once and cannot change its vote.
     * @param proposalId Proposal identifier.
     * @param support True to vote in favour, false to vote against.
     */
    function vote(uint256 proposalId, bool support) external {
        Proposal storage proposal = proposals[proposalId];

        require(proposal.proposer != address(0), "Proposal does not exist");
        require(block.timestamp >= proposal.startTime, "Voting period has not started");
        require(block.timestamp < proposal.endTime, "Voting period ended");
        require(!proposal.hasVoted[msg.sender], "Already voted");
        require(!proposal.cancelled, "Proposal was cancelled");
        require(!proposal.executed, "Proposal already executed");

        // Same snapshot for every voter, so tokens moved after the proposal was created cannot vote twice
        uint256 votes = governanceToken.getPastVotes(msg.sender, proposal.startTime - 1);
        require(votes > 0, "No voting power");

        proposal.hasVoted[msg.sender] = true;
        proposal.votedFor[msg.sender] = support;
        
        if (support) {
            proposal.forVotes += votes;
        } else {
            proposal.againstVotes += votes;
        }

        emit Voted(proposalId, msg.sender, support, votes);
    }

    /**
     * @notice Cancels a proposal that has not been executed. Proposer or owner only.
     * @dev Also possible after the proposal has been approved by vote.
     * @param proposalId Proposal identifier.
     */
    function cancelProposal(uint256 proposalId) external {
        Proposal storage proposal = proposals[proposalId];

        require(proposal.proposer != address(0), "Proposal does not exist");
        require(!proposal.executed, "Proposal already executed");
        require(!proposal.cancelled, "Proposal is cancelled");
        require(
            msg.sender == proposal.proposer || msg.sender == owner(),
            "Not authorized to cancel"
        );

        proposal.cancelled = true;

        emit ProposalCancelled(proposalId);
    }

    /**
     * @notice Pays a proposal that reached quorum and has more votes for than against.
     * @dev Callable by anyone once voting ends. There is no timelock and no expiry.
     *      If the payment fails everything reverts, so it can be retried.
     * @param proposalId Proposal identifier.
     */
    function executeProposal(uint256 proposalId) external {
        Proposal storage proposal = proposals[proposalId];

        require(proposal.proposer != address(0), "Proposal does not exist");
        require(block.timestamp >= proposal.endTime, "Voting not ended");
        require(!proposal.executed, "Proposal already executed");
        require(!proposal.cancelled, "Proposal is cancelled");
        require(
            proposal.forVotes + proposal.againstVotes >= quorumVotes,
            "Quorum not reached"
        );
        require(proposal.forVotes > proposal.againstVotes, "Proposal not approved");

        proposal.executed = true;

        treasury.approveProposal(proposalId);
        treasury.spendFunds(proposalId, proposal.recipient, proposal.amount, proposal.token);

        emit ProposalExecuted(proposalId);
    }
    
}

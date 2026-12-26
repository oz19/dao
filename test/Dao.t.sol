// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "forge-std/Test.sol";
import "src/DaoTreasury.sol";

contract DaoTest is Test {
    DaoGovernanceToken token;
    DaoTreasury treasury;
    Dao dao;

    address alice = makeAddr("alice"); // 100 votes
    address bob = makeAddr("bob"); // 200 votes
    address carol = makeAddr("carol"); // no votes
    address recipient = makeAddr("recipient");

    uint256 constant START = 1_000_000;

    function setUp() public {
        vm.warp(START - 1);
        token = new DaoGovernanceToken("Governance", "GOV", 1000);
        treasury = new DaoTreasury(address(0));
        dao = new Dao(address(token), address(treasury), 10, 1 days, 150);
        treasury.setDao(address(dao));
        vm.deal(address(treasury), 10 ether);

        token.transfer(alice, 100);
        token.transfer(bob, 200);
        vm.prank(alice);
        token.delegate(alice);
        vm.prank(bob);
        token.delegate(bob);
        vm.warp(START);
    }

    function _propose() internal returns (uint256) {
        vm.prank(alice);
        return dao.createProposal("Pay", recipient, 1 ether, address(0));
    }

    function _vote(address voter, uint256 id, bool support) internal {
        vm.prank(voter);
        dao.vote(id, support);
    }

    function test_constructor_storesConfigAndEmits() public {
        vm.expectEmit();
        emit Dao.ConfigUpdated(1, 2, 3);
        Dao other = new Dao(address(token), address(treasury), 1, 2, 3);
        assertEq(address(other.governanceToken()), address(token));
        assertEq(address(other.treasury()), address(treasury));
        assertEq(other.proposalThreshold(), 1);
        assertEq(other.votingPeriod(), 2);
        assertEq(other.quorumVotes(), 3);
    }

    function test_createProposal_emitsAndIncrementsId() public {
        vm.expectEmit(address(dao));
        emit Dao.ProposalCreated(0, alice, "Pay", recipient, 1 ether, address(0), START, START + 1 days);
        assertEq(_propose(), 0);
        assertEq(_propose(), 1);
        assertEq(dao.proposalCount(), 2);
    }

    function test_createProposal_reverts() public {
        vm.expectRevert("Insufficient voting power to create proposals");
        vm.prank(carol);
        dao.createProposal("Pay", recipient, 1, address(0));

        vm.startPrank(alice);
        vm.expectRevert("Description cannot be empty");
        dao.createProposal("", recipient, 1, address(0));
        vm.expectRevert("Invalid recipient address");
        dao.createProposal("Pay", address(0), 1, address(0));
        vm.expectRevert("Amount must be greater than zero");
        dao.createProposal("Pay", recipient, 0, address(0));
        vm.stopPrank();
    }

    function test_vote_emitsForBothSides() public {
        uint256 id = _propose();
        vm.expectEmit(address(dao));
        emit Dao.Voted(id, alice, true, 100);
        _vote(alice, id, true);
        vm.expectEmit(address(dao));
        emit Dao.Voted(id, bob, false, 200);
        _vote(bob, id, false);
    }

    function test_vote_reverts() public {
        vm.expectRevert("Proposal does not exist");
        dao.vote(99, true);

        uint256 id = _propose();
        vm.expectRevert("No voting power");
        _vote(carol, id, true);

        _vote(alice, id, true);
        vm.expectRevert("Already voted");
        _vote(alice, id, true);

        vm.warp(START + 1 days);
        vm.expectRevert("Voting period ended");
        _vote(bob, id, true);
    }

    function test_vote_revertsWhenCancelled() public {
        uint256 id = _propose();
        vm.prank(alice);
        dao.cancelProposal(id);
        vm.expectRevert("Proposal was cancelled");
        _vote(bob, id, true);
    }

    /**
     * @dev These two checks are defensive: they can only fail if time moves backwards.
     */
    function test_vote_defensiveTimeChecks() public {
        uint256 id = _propose();
        vm.warp(START - 1);
        vm.expectRevert("Voting period has not started");
        _vote(alice, id, true);

        vm.warp(START);
        _vote(bob, id, true);
        vm.warp(START + 1 days);
        dao.executeProposal(id);
        vm.warp(START);
        vm.expectRevert("Proposal already executed");
        _vote(alice, id, true);
    }

    function test_cancelProposal_byProposerAndOwner() public {
        uint256 first = _propose();
        uint256 second = _propose();
        vm.expectEmit(address(dao));
        emit Dao.ProposalCancelled(first);
        vm.prank(alice);
        dao.cancelProposal(first);
        vm.expectEmit(address(dao));
        emit Dao.ProposalCancelled(second);
        dao.cancelProposal(second);
    }

    function test_cancelProposal_reverts() public {
        vm.expectRevert("Proposal does not exist");
        dao.cancelProposal(99);

        uint256 id = _propose();
        vm.expectRevert("Not authorized to cancel");
        vm.prank(bob);
        dao.cancelProposal(id);

        dao.cancelProposal(id);
        vm.expectRevert("Proposal is cancelled");
        dao.cancelProposal(id);
    }

    function test_executeProposal_paysOnceAndCannotBeCancelled() public {
        uint256 id = _propose();
        _vote(bob, id, true);
        _vote(alice, id, false);
        vm.warp(START + 1 days);
        vm.expectEmit(address(dao));
        emit Dao.ProposalExecuted(id);
        dao.executeProposal(id);
        assertEq(recipient.balance, 1 ether);

        vm.expectRevert("Proposal already executed");
        dao.executeProposal(id);
        vm.expectRevert("Proposal already executed");
        dao.cancelProposal(id);
    }

    function test_executeProposal_reverts() public {
        vm.expectRevert("Proposal does not exist");
        dao.executeProposal(99);

        uint256 noQuorum = _propose();
        uint256 rejected = _propose();
        uint256 cancelled = _propose();
        _vote(alice, noQuorum, true);
        _vote(alice, rejected, true);
        _vote(bob, rejected, false);
        dao.cancelProposal(cancelled);

        vm.expectRevert("Voting not ended");
        dao.executeProposal(noQuorum);

        vm.warp(START + 1 days);
        vm.expectRevert("Quorum not reached");
        dao.executeProposal(noQuorum);
        vm.expectRevert("Proposal not approved");
        dao.executeProposal(rejected);
        vm.expectRevert("Proposal is cancelled");
        dao.executeProposal(cancelled);
        assertEq(recipient.balance, 0);
    }
}

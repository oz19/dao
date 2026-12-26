// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "forge-std/Test.sol";
import "src/DaoTreasury.sol";

/**
 * @dev Minimal USDT-like token: transfers do not return a boolean.
 */
contract NoReturnToken {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address, uint256) external {}

    function transfer(address to, uint256 amount) external {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
    }

    function transferFrom(address from, address to, uint256 amount) external {
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
    }
}

/**
 * @dev Regression tests for the issues found in the security analysis.
 */
contract DaoSecurityTest is Test {
    DaoGovernanceToken token;
    DaoTreasury treasury;
    Dao dao;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address carol = makeAddr("carol");
    address recipient = makeAddr("recipient");

    function setUp() public {
        vm.warp(1_000_000);
        token = new DaoGovernanceToken("Governance", "GOV", 1000);
        treasury = new DaoTreasury(address(0));
        dao = _newDao();
        treasury.setDao(address(dao));
        vm.deal(address(treasury), 10 ether);

        token.transfer(alice, 100);
        token.transfer(bob, 200);
        vm.prank(alice);
        token.delegate(alice);
        vm.prank(bob);
        token.delegate(bob);
        skip(1);
    }

    function _newDao() internal returns (Dao) {
        return new Dao(address(token), address(treasury), 10, 1 days, 150);
    }

    function _pass(Dao target, address asset, uint256 amount) internal returns (uint256 id) {
        vm.startPrank(bob);
        id = target.createProposal("Pay", recipient, amount, asset);
        target.vote(id, true);
        vm.stopPrank();
        skip(1 days);
        target.executeProposal(id);
    }

    function test_executeProposal_spendsTreasuryEth() public {
        _pass(dao, address(0), 1 ether);
        assertEq(recipient.balance, 1 ether);
    }

    function test_vote_transferredTokensCannotVoteAgain() public {
        vm.startPrank(alice);
        uint256 id = dao.createProposal("Pay", recipient, 1, address(0));
        dao.vote(id, true);
        token.transfer(carol, 100);
        vm.stopPrank();

        vm.startPrank(carol);
        token.delegate(carol);
        skip(1);
        vm.expectRevert("No voting power");
        dao.vote(id, true);
        vm.stopPrank();
    }

    function test_createProposal_tokensReceivedInSameBlockDoNotCount() public {
        token.transfer(carol, 500);
        vm.startPrank(carol);
        token.delegate(carol);
        vm.expectRevert("Insufficient voting power to create proposals");
        dao.createProposal("Pay", recipient, 1, address(0));
        vm.stopPrank();
    }

    function test_delegate_movesVotesButNotTokens() public {
        vm.prank(alice);
        token.delegate(bob);
        assertEq(token.balanceOf(alice), 100);
        assertEq(token.balanceOf(bob), 200);
        assertEq(token.getVotingPower(alice), 0);
        assertEq(token.getVotingPower(bob), 300);

        vm.prank(alice);
        token.delegate(carol);
        assertEq(token.getVotingPower(bob), 200);
        assertEq(token.getVotingPower(carol), 100);
        assertEq(token.balanceOf(bob), 200);
    }

    function test_treasury_supportsTokensWithoutReturnValue() public {
        NoReturnToken usdt = new NoReturnToken();
        usdt.mint(address(this), 10);
        treasury.fundTreasuryWithToken(address(usdt), 10);
        _pass(dao, address(usdt), 4);
        treasury.emergencyWithdraw(address(usdt), 6, carol);
        assertEq(usdt.balanceOf(recipient), 4);
        assertEq(usdt.balanceOf(carol), 6);
    }

    function test_setDao_newDaoCanReuseProposalIds() public {
        assertEq(_pass(dao, address(0), 1 ether), 0);
        Dao newDao = _newDao();
        treasury.setDao(address(newDao));
        assertEq(_pass(newDao, address(0), 1 ether), 0);
        assertEq(recipient.balance, 2 ether);
    }

    function test_emergencyWithdraw_revertsAboveBalance() public {
        vm.expectRevert("Insufficient ETH balance");
        treasury.emergencyWithdraw(address(0), 11 ether, carol);
        vm.expectRevert("Insufficient token balance");
        treasury.emergencyWithdraw(address(token), 1, carol);
    }

    function test_constructor_validatesParameters() public {
        vm.expectRevert("Invalid governance token address");
        new Dao(address(0), address(treasury), 10, 1 days, 150);
        vm.expectRevert("Invalid treasury address");
        new Dao(address(token), address(0), 10, 1 days, 150);
        vm.expectRevert("Voting period must be greater than zero");
        new Dao(address(token), address(treasury), 10, 0, 150);
        vm.expectRevert("Quorum must be greater than zero");
        new Dao(address(token), address(treasury), 10, 1 days, 0);
    }
}

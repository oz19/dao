// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "forge-std/Test.sol";
import "src/DaoTreasury.sol";

/**
 * @dev Contract without a receive function, used to make ETH transfers fail.
 */
contract EthRejecter {}

/**
 * @dev This test contract plays the role of the owner; `daoAddr` plays the DAO.
 */
contract DaoTreasuryTest is Test {
    DaoTreasury treasury;
    DaoGovernanceToken token;

    address daoAddr = makeAddr("dao");
    address alice = makeAddr("alice");
    address rejecter;

    function setUp() public {
        treasury = new DaoTreasury(daoAddr);
        token = new DaoGovernanceToken("Token", "TKN", 1000);
        rejecter = address(new EthRejecter());
    }

    function _approve(uint256 id) internal {
        vm.prank(daoAddr);
        treasury.approveProposal(id);
    }

    function _expectNotOwner() internal {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        vm.prank(alice);
    }

    function test_setDao_updatesDao() public {
        vm.expectEmit(address(treasury));
        emit DaoTreasury.DaoSet(alice);
        treasury.setDao(alice);
        assertEq(address(treasury.dao()), alice);
    }

    function test_setDao_reverts() public {
        vm.expectRevert("Invalid DAO address");
        treasury.setDao(address(0));
        _expectNotOwner();
        treasury.setDao(alice);
    }

    function test_fundTreasuryWithEth() public {
        vm.expectEmit(address(treasury));
        emit DaoTreasury.TreasuryFunded(address(this), 1 ether);
        treasury.fundTreasuryWithEth{value: 1 ether}();
        assertEq(address(treasury).balance, 1 ether);

        vm.expectRevert("Must fund ETH");
        treasury.fundTreasuryWithEth();
    }

    function test_receive_acceptsEth() public {
        vm.expectEmit(address(treasury));
        emit DaoTreasury.TreasuryFunded(address(this), 1 ether);
        (bool success,) = address(treasury).call{value: 1 ether}("");
        assertTrue(success);
        assertEq(address(treasury).balance, 1 ether);
    }

    function test_fundTreasuryWithToken() public {
        token.approve(address(treasury), 100);
        vm.expectEmit(address(treasury));
        emit DaoTreasury.TreasuryFunded(address(this), 100);
        treasury.fundTreasuryWithToken(address(token), 100);
        assertEq(token.balanceOf(address(treasury)), 100);
    }

    function test_fundTreasuryWithToken_reverts() public {
        vm.expectRevert("Invalid token address");
        treasury.fundTreasuryWithToken(address(0), 1);
        vm.expectRevert("Amount must be greater than zero");
        treasury.fundTreasuryWithToken(address(token), 0);
    }

    function test_emergencyWithdraw_eth() public {
        vm.deal(address(treasury), 3 ether);
        vm.expectEmit(address(treasury));
        emit DaoTreasury.EmergencyWithdrawal(alice, 2 ether, address(0));
        treasury.emergencyWithdraw(address(0), 2 ether, alice);
        assertEq(alice.balance, 2 ether);
        assertEq(address(treasury).balance, 1 ether);
    }

    function test_emergencyWithdraw_token() public {
        token.transfer(address(treasury), 100);
        treasury.emergencyWithdraw(address(token), 60, alice);
        assertEq(token.balanceOf(alice), 60);
        assertEq(token.balanceOf(address(treasury)), 40);
    }

    function test_emergencyWithdraw_reverts() public {
        vm.deal(address(treasury), 1 ether);
        vm.expectRevert("Invalid recipient address");
        treasury.emergencyWithdraw(address(0), 1, address(0));
        vm.expectRevert("Amount must be greater than zero");
        treasury.emergencyWithdraw(address(0), 0, alice);
        vm.expectRevert("ETH withdrawal failed");
        treasury.emergencyWithdraw(address(0), 1, rejecter);
        _expectNotOwner();
        treasury.emergencyWithdraw(address(0), 1, alice);
    }

    function test_approveProposal() public {
        vm.expectEmit(address(treasury));
        emit DaoTreasury.ProposalApproved(7);
        _approve(7);
        assertTrue(treasury.approvedProposals(daoAddr, 7));

        vm.expectRevert("Proposal already approved");
        _approve(7);
        vm.expectRevert("Only DAO can approve proposals");
        treasury.approveProposal(8);
    }

    function test_spendFunds_eth() public {
        vm.deal(address(treasury), 1 ether);
        _approve(0);
        vm.expectEmit(address(treasury));
        emit DaoTreasury.FundsSpent(0, alice, 1 ether, address(0));
        vm.prank(daoAddr);
        treasury.spendFunds(0, alice, 1 ether, address(0));
        assertEq(alice.balance, 1 ether);
        assertTrue(treasury.executedProposals(daoAddr, 0));

        vm.expectRevert("Proposal already executed");
        vm.prank(daoAddr);
        treasury.spendFunds(0, alice, 1 ether, address(0));
    }

    function test_spendFunds_token() public {
        token.transfer(address(treasury), 100);
        _approve(0);
        vm.prank(daoAddr);
        treasury.spendFunds(0, alice, 100, address(token));
        assertEq(token.balanceOf(alice), 100);
    }

    function test_spendFunds_reverts() public {
        vm.expectRevert("Only DAO can spend funds");
        treasury.spendFunds(0, alice, 1, address(0));

        vm.startPrank(daoAddr);
        vm.expectRevert("Proposal is not approved");
        treasury.spendFunds(0, alice, 1, address(0));

        treasury.approveProposal(0);
        vm.expectRevert("Invalid recipient");
        treasury.spendFunds(0, address(0), 1, address(0));
        vm.expectRevert("Amount must be greater than zero");
        treasury.spendFunds(0, alice, 0, address(0));
        vm.expectRevert("Insufficient ETH balance");
        treasury.spendFunds(0, alice, 1, address(0));
        vm.expectRevert("Insufficient token balance");
        treasury.spendFunds(0, alice, 1, address(token));

        vm.deal(address(treasury), 1 ether);
        vm.expectRevert("Transfer failed");
        treasury.spendFunds(0, rejecter, 1, address(0));
        vm.stopPrank();
    }
}

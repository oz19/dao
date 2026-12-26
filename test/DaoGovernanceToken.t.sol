// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import "forge-std/Test.sol";
import "src/DaoGovernanceToken.sol";

contract DaoGovernanceTokenTest is Test {
    DaoGovernanceToken token;
    address alice = makeAddr("alice");

    function setUp() public {
        token = new DaoGovernanceToken("Governance", "GOV", 1000);
    }

    function test_constructor_setsMetadataAndSupply() public view {
        assertEq(token.name(), "Governance");
        assertEq(token.symbol(), "GOV");
        assertEq(token.totalSupply(), 1000);
        assertEq(token.balanceOf(address(this)), 1000);
        assertEq(token.owner(), address(this));
    }

    function test_clock_usesTimestamps() public {
        vm.warp(12345);
        assertEq(token.clock(), 12345);
        assertEq(token.CLOCK_MODE(), "mode=timestamp");
    }

    function test_getVotingPower_requiresDelegation() public {
        assertEq(token.getVotingPower(address(this)), 0);
        token.delegate(address(this));
        assertEq(token.getVotingPower(address(this)), 1000);
    }

    function test_mint_increasesBalanceAndVotes() public {
        vm.prank(alice);
        token.delegate(alice);
        token.mint(alice, 50);
        assertEq(token.balanceOf(alice), 50);
        assertEq(token.getVotingPower(alice), 50);
        assertEq(token.totalSupply(), 1050);
    }

    function test_mint_revertsForNonOwner() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        vm.prank(alice);
        token.mint(alice, 1);
    }

    function test_burn_reducesBalanceAndVotes() public {
        token.delegate(address(this));
        token.burn(400);
        assertEq(token.totalSupply(), 600);
        assertEq(token.getVotingPower(address(this)), 600);
    }
}

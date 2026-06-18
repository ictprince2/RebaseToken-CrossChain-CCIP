// SPDX License-Identifier: MIT

pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {RebaseToken} from "src/RebaseToken.sol";
import {Vault} from "src/Vault.sol";

import {IRebaseToken} from "src/Interfaces/IRebaseToken.sol";

contract RabaseTokenTest is Test {
    RebaseToken private rebaseToken;
    Vault private vault;

    address public Owner = makeAddr("owner");
    address public user = makeAddr("user");
    uint256 private constant AMOUNT = 1e18;

    function setUp() external {
        vm.startPrank(user);

        rebaseToken = new RebaseToken();
        vault = new Vault(IRebaseToken(address(rebaseToken)));
        rebaseToken.grantMintAndBurnRole(address(vault));
        (bool success,) = payable(address(vault)).call{value: 1e18}("");
        vm.stopPrank();
    }

    function testDepositLinear(uint256 amount) public {
        // vm.assume(amount > 1e5);
        amount = bound(amount, 1e5, type(uint96).max);
        // deposit
        vm.startPrank(user);
        vm.deal(user, amount);
        vault.deposit{value: amount}();
        // 2. chcek the Rebase balance
        uint256 startingBalance = rebaseToken.balanceOf(user);
        console.log("startingBalance", startingBalance);
        assertEq(startingBalance, amount);
        // 3. warp the time and check the balance again
        vm.warp(block.timestamp + 1 hours);
        uint256 middleBalance = rebaseToken.balanceOf(user);
        // the Gt means Greater than , so it simple means the middleBalance is greater than the startingBalance
        assertGt(middleBalance, startingBalance);
        // 4. warp the time again by the same amount and check the balance again
        vm.warp(block.timestamp + 1 hours);
        uint256 endingBalance = rebaseToken.balanceOf(user);
        assertGt(endingBalance, middleBalance);

        //as long as we don't interact with the protocol at all the interest rate will be linear.or should be , that's what we will be checking
        assertApproxEqAbs(endingBalance - middleBalance, middleBalance - startingBalance, 1);

        // will check moe about this assert above
        vm.stopPrank();
    }

    function testRedeemStraightAway(uint256 amount) public {
        amount = bound(amount, 1e5, type(uint96).max);
        vm.startPrank(user);
        vm.deal(user, amount);
        //deposit
        vault.deposit{value: amount}();
        assertEq(rebaseToken.balanceOf(user), amount);
        //redeem  amount

        vault.redeem(type(uint256).max);

        assertEq(rebaseToken.balanceOf(user), 0);

        assertEq(address(user).balance, amount);
        vm.stopPrank();
    }

    function addRewardToTheVault(uint256 rewardAmount) public {
        (bool success,) = payable(address(vault)).call{value: rewardAmount}("");
    }

    function testRedeemAfterTimeHasPassed(uint256 depositAmount, uint256 time) public {
        time = bound(time, 1, 365 days); // maximum time of 2.5 * 10^21 years !!!1
        depositAmount = bound(depositAmount, 1e5, type(uint96).max);

        vm.deal(user, depositAmount);
        vm.prank(user);

        //deposit
        vault.deposit{value: depositAmount}();

        //warp the time
        vm.warp(block.timestamp + time);
        // uint256 reward = (depositAmount * time) / 365 days;

        uint256 balanceAfterSomeTimeHasPassed = rebaseToken.balanceOf(user);

        //add the reward to the vault
        vm.deal(Owner, balanceAfterSomeTimeHasPassed - depositAmount);
        vm.prank(Owner);
        addRewardToTheVault(balanceAfterSomeTimeHasPassed - depositAmount);
        // // redeem
        vm.prank(user);
        vault.redeem(type(uint256).max);

        uint256 ethBalance = address(user).balance;

        assertEq(ethBalance, balanceAfterSomeTimeHasPassed);
        assertGt(ethBalance, depositAmount);
    }

    function testTransfer(uint256 amount, uint256 amountToSend) public {
        amount = bound(amount, 1e5 + 1e5, type(uint96).max);
        amountToSend = bound(amountToSend, 1e5, amount - 1e5); //the amount should be greater than the amount to send

        //deposit
        vm.deal(user, amount);
        vm.prank(user);
        vault.deposit{value: amount}();

        address user2 = makeAddr("user2");
        uint256 userBalance = rebaseToken.balanceOf(user);
        uint256 user2Balance = rebaseToken.balanceOf(user2);
        assertEq(userBalance, amount);
        assertEq(user2Balance, 0);

        //owner reduce the interest rate
        vm.prank(user);
        rebaseToken.setInterestRate(4e10);

        //transfer
        vm.prank(user);
        rebaseToken.transfer(user2, amountToSend);

        uint256 userBalanceafterTransfer = rebaseToken.balanceOf(user);
        uint256 user2BalanceafterTransfer = rebaseToken.balanceOf(user2);
        assertEq(userBalanceafterTransfer, userBalance - amountToSend);
        assertEq(user2BalanceafterTransfer, amountToSend);

        // check user interest rate has been inherited (5e10 not 4e10)
        assertEq(rebaseToken.getUserInterestRate(user), 1e18);
        assertEq(rebaseToken.getUserInterestRate(user2), 1e18);
    }

    function testCanNotSetInterestRate(uint256 newInterestRate) public {
        vm.prank(Owner);
        vm.expectRevert();
        rebaseToken.setInterestRate(newInterestRate);
    }

    function testCanNotMintAndBurn() public {
        vm.startPrank(user);
        vm.expectRevert();
        rebaseToken.mint(user, 100);
        vm.expectRevert();
        rebaseToken.burn(user, 100);
    }

    function testGetPrincipleAmount(uint256 amount) public {
        amount = bound(amount, 1e5, type(uint96).max);

        vm.deal(user, amount);
        vm.prank(user);
        vault.deposit{value: amount}();

        assertEq(rebaseToken.principleBalanceOf(user), amount);

        //we want to make sure after time has passed it will remain the same
        vm.warp(block.timestamp + 1 hours);
        assertEq(rebaseToken.principleBalanceOf(user), amount);
    }

    function testGetRebaseTokenAddress() public {
        assertEq(vault.getRebaseTokenAddress(), address(rebaseToken));
    }

    function testInterestRateCanOnlyDecrease(uint256 newInterestRate) public {
        uint256 intialInterestRate = rebaseToken.getInteresRate();
        newInterestRate = bound(newInterestRate, intialInterestRate, type(uint96).max);

        vm.prank(user);
        vm.expectPartialRevert(bytes4(RebaseToken.RebaseToken__interestCanOnlyDecrease.selector));
        rebaseToken.setInterestRate(newInterestRate);
        assertEq(rebaseToken.getInteresRate(), intialInterestRate);
    }
}

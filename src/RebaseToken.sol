// SPDX License-Identifier: MIT

pragma solidity ^0.8.19;

import {ERC20} from "lib/openzepplin-contracts/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "lib/openzepplin-contracts/contracts/access/Ownable.sol";
import {AccessControl} from "lib/openzepplin-contracts/contracts/access/AccessControl.sol";

/**
 * @title RebaseToken
 * @author ICT PRINCE
 * @notice this is a Cross-chain rebase token that incentivies users that deposits into the vault
 * @notice The interest rate in the  smart contract can only decrease
 * @notice Each user will have their own interest rate that is the  global interest rate at the time of depositing
 */
contract RebaseToken is ERC20, Ownable, AccessControl {
    //error //

    error RebaseToken__interestCanOnlyDecrease(uint256 s_newInterestRate, uint256 _newInterestRate);

    // state variable///

    uint256 private constant PRECISION_FACTOR = 1e18;

    bytes32 private constant MINT_AND_BURN_ROLE = keccak256("MINT_AND_BURN_ROLE");

    uint256 private s_InterestRate = 1e18;

    mapping(address => uint256) private s_userInterestRate;

    mapping(address => uint256) private s_userLastUpdatedTimeStamp;

    //events//

    event InterestRateSet(uint256 _InterestRate);

    constructor() ERC20("RebaseToken", "RBT") Ownable() {}

    function grantMintAndBurnRole(address _account) external onlyOwner {
        _grantRole(MINT_AND_BURN_ROLE, _account);
    }

    /**
     * @notice this set interest rate in the contract
     * @param _newInterestRate is the New interest rate to set
     * @dev this interest can only decrease
     */
    function setInterestRate(uint256 _newInterestRate) external onlyOwner {
        // set the intereat rate
        // we want the interest rate to decrease
        if (_newInterestRate >= s_InterestRate) {
            revert RebaseToken__interestCanOnlyDecrease(s_InterestRate, _newInterestRate);
        }

        s_InterestRate = _newInterestRate;

        emit InterestRateSet(_newInterestRate);
    }

    /**
     * @notice Mint the user token when they deposit into the vault
     * @param _to The user to mint the token to
     * @param _amount the amount of token to mint
     *
     */

    function mint(address _to, uint256 _amount) external onlyRole(MINT_AND_BURN_ROLE) {
        _mintAccuredInterest(_to);
        s_userInterestRate[_to] = s_InterestRate;
        _mint(_to, _amount);
    }

    /**
     * @notice burn the user token when they withdraw
     * @param _from The user to burn token from
     * @param _amount The amount of token to burn
     */
    function burn(address _from, uint256 _amount) external onlyRole(MINT_AND_BURN_ROLE) {
        if (_amount == type(uint256).max) {
            _amount = balanceOf(_from);
        }
        //mitigate against dust
        _mintAccuredInterest(_from);
        _burn(_from, _amount);
    }

    /**
     * @notice Get the principle balance of a user . the amount of token that has been minted to the user,
     * / not including any interest that has accrued since the last time the user interacted with the protocol
     * @param _user the user to get the principle balance for
     * @return The principle balance of the user
     */

    function principleBalanceOf(address _user) external view returns (uint256) {
        return super.balanceOf(_user);
    }

    /**
     * @notice this calculate the balance of the user including interest rate that has accumulated since the last  update
     *(principle balance) * some interest rate that has accrude
     * @param _user the user to calculatge the balance of
     * @return The balance of the user including the interest rate that has accumulated since the last  Update
     */
    function balanceOf(address _user) public view override returns (uint256) {
        // get the current principle balance of the user(the number of token that has actually been minted to the user)
        // multiply the cuurent principle by the interest rate

        return (super.balanceOf(_user) * _calculateUserAccumolatedInterestSinceLastUpdate(_user)) / PRECISION_FACTOR;

        // why we divide by precision factor is cuz the precision of balanceOf and _calculateUserAccumolatedInterestSinceLastUpdate
        //when multiplied goes to 16 decimal precision , so dividing with the PREECISION_FACTOR brings it back to 1e18
    }

    /**
     * @notice Transfer token from one user to another
     * @param _recipient The user to send token to
     * @param _amount the amount of token to transfer
     * @return true if the transfer was successful
     */

    function transfer(address _recipient, uint256 _amount) public override returns (bool) {
        _mintAccuredInterest(msg.sender);
        _mintAccuredInterest(_recipient);

        if (_amount == type(uint256).max) {
            _amount = balanceOf(msg.sender);
        }
        //we want to check if the recipient already has interest rate, and if they don't we want to set it with the interest rate of the sender..
        //we cant use the contract interest for this
        if (balanceOf(_recipient) == 0) {
            s_userInterestRate[_recipient] = s_userInterestRate[msg.sender]; //alot of explaining to be done here
        }
        return super.transfer(_recipient, _amount);
    }

    /**
     * @notice Transfer token from one user to another
     * @param _sender The user to sender the token from
     * @param _recipient The user to send token to
     * @param _amount the amount of token to transfer
     * @return true if the transfer was successful
     */
    function transferFrom(address _sender, address _recipient, uint256 _amount) public override returns (bool) {
        _mintAccuredInterest(_sender);
        _mintAccuredInterest(_recipient);

        if (_amount == type(uint256).max) {
            _amount = balanceOf(_sender);
        }

        if (balanceOf(_recipient) == 0) {
            s_userInterestRate[_recipient] = s_userInterestRate[_sender]; //alot of explaining to be done here
        }
        return super.transferFrom(_sender, _recipient, _amount);
    }

    /**
     * @notice calculate the interest that has accumulated since the last update
     * @param _user The user to calculate the interest accumulated for
     * @return The interest that has accumulated since the last update
     */

    function _calculateUserAccumolatedInterestSinceLastUpdate(address _user) internal view returns (uint256) {
        // This calculate the interest rate accumulated since last update
        // This is going to be a linear Growth with time
        // (1) calaculate the time since last update
        // (2) calculate the amount of linear Growth
        // (principleAmount) + principleAmount *userInterestRate*timeElasped
        // linear growth ->  principleAmount(1 + userInterestRate*timeElasped ) // we look into how linear calculation works
        // if we have 10 principle amount, user interest being 0.5 token per seconds and the time 2  seconds
        // 10 + (10 + 0.5 + 2)

        uint256 timeElasped = block.timestamp - s_userLastUpdatedTimeStamp[_user];
        // my little note for this s_userLastUpdatedTimeStamp[_user] !>
        // the last tme the balance was update , the last time they minted tokens ,
        // how much time has accrude since their interest rate was last minted to them

        uint256 linearInterest = (PRECISION_FACTOR + (s_userInterestRate[_user] * timeElasped));
        return linearInterest;
    }

    /**
     * @notice Mint the accrued interest to the user since the last time update orand they interact with the protocol (e.g burn, mint, transfer)
     * @param _user The user to mint the accrued interest to
     */

    function _mintAccuredInterest(address _user) internal {
        // find their balance of their rebase token that has been minted by the user -> principle Balance
        uint256 PreviousPrincipleBalance = super.balanceOf(_user);
        // calculate their current balance including any interest
        uint256 currentBalance = balanceOf(_user);
        // calculate the number of tokens that is to be minted to the user ->(2)-(1)
        uint256 balanceInterest = currentBalance - PreviousPrincipleBalance;
        // set the user last time stamp

        s_userLastUpdatedTimeStamp[_user] = block.timestamp;
        //after this effect , // call _mint to mint the token to the user

        _mint(_user, balanceInterest);
    }

    // we want to store and keep track of user interest rate

    /**
     * @notice gets interest rate that is currently set for the contract any future deposits will get this interest rate.
     * @return the interest rate for the contract
     */
    function getInteresRate() public view returns (uint256) {
        return s_InterestRate;
    }

    /**
     * @notice this get the user interest rate
     * @param _user the user interest rate amount to
     * @return the interest rate for the user
     */

    function getUserInterestRate(address _user) public view returns (uint256) {
        return s_userInterestRate[_user];
    }
}

// Kodak system
// code ack system

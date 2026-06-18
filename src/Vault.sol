// SPDX License-Identifier: MIT

pragma solidity ^0.8.24;

import {RebaseToken} from "src/RebaseToken.sol";
import {IRebaseToken} from "src/Interfaces/IRebaseToken.sol";

contract Vault {
    // we want to pass the token address to the constructor
    // create a deposit funciton that mint token to the user equal to the amount of ETG they sent
    // create a redeem function that burn token from the user and send the user ETH
    // create a way to add reward to the vault

    error Vault_RedeemFailed();

    IRebaseToken private immutable i_RebaseToken;

    event Deposited(address indexed user, uint256 amount);
    //indexed allows you to index or sort the event by that variable..
    event Redeemed(address indexed user, uint256 amount);

    constructor(IRebaseToken _rebaseToken) {
        i_RebaseToken = _rebaseToken;
    }

    receive() external payable {}

    /**
     * @notice allow user to deposit ETH into the vault and mint Rebase token in return
     */
    function deposit() external payable {
        // first we want to use the Eth the user has sent to mint the token to the user
        i_RebaseToken.mint(msg.sender, msg.value);
        // we could also wrap the i_rebaseToken with the interface
        //but instead we will set it in the construtor since it safe there

        emit Deposited(msg.sender, msg.value);
    }

    /**
     * @notice allow user to redeem user token for Eth ..
     * @param _amount the amount of rebase token to redeem
     */

    function redeem(uint256 _amount) external {
        if (_amount == type(uint256).max) {
            _amount = i_RebaseToken.balanceOf(msg.sender);
        }
        //we want to burn the _user token

        i_RebaseToken.burn(msg.sender, _amount);
        //and then transfer Eth to the _user
        (bool success,) = payable(msg.sender).call{value: _amount}("");
        if (!success) {
            revert Vault_RedeemFailed();
        }
        emit Redeemed(msg.sender, _amount);
    }

    /**
     * @notice Get the address of rebase token
     * @return return the address of rebase token
     */
    function getRebaseTokenAddress() external view returns (address) {
        return address(i_RebaseToken);
    }
}

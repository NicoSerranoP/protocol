// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {ERC20} from "../../src/misc/ERC20.sol";

/// @notice Testnet stand-in for USDC: 6 decimals, and anyone can mint any amount to anyone
contract MockUSDC is ERC20 {
    constructor() ERC20(6) {
        name = "USD Coin";
        symbol = "USDC";
        wards[address(this)] = 1;
    }

    function faucet(address to, uint256 value) external {
        this.mint(to, value);
    }
}

// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {IERC20} from "../../src/misc/interfaces/IERC20.sol";

import {IAsyncVault} from "../../src/vaults/interfaces/IAsyncVault.sol";

/// @notice Minimal contract that invests in an async ERC-7540 vault on its owner's instructions: it is the
///         vault's controller and owner, so it needs no operator approval. The deposit and the redemption
///         each take a request, the manager's approval on the hub, and a claim.
contract VaultInvestor {
    address public immutable owner;

    error NotOwner();

    modifier onlyOwner() {
        require(msg.sender == owner, NotOwner());
        _;
    }

    constructor(address owner_) {
        owner = owner_;
    }

    function requestDeposit(IAsyncVault vault, uint256 assets) external onlyOwner returns (uint256 requestId) {
        IERC20(vault.asset()).approve(address(vault), assets);
        return vault.requestDeposit(assets, address(this), address(this));
    }

    function claimDeposit(IAsyncVault vault) external onlyOwner returns (uint256 shares) {
        return vault.mint(vault.maxMint(address(this)), address(this), address(this));
    }

    function requestRedeem(IAsyncVault vault, uint256 shares) external onlyOwner returns (uint256 requestId) {
        return vault.requestRedeem(shares, address(this), address(this));
    }

    function claimRedeem(IAsyncVault vault) external onlyOwner returns (uint256 assets) {
        return vault.redeem(vault.maxRedeem(address(this)), address(this), address(this));
    }

    function pull(IERC20 token, address to, uint256 amount) external onlyOwner {
        token.transfer(to, amount);
    }
}

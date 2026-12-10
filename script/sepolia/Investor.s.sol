// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {PoolContext} from "./PoolContext.sol";
import {Deployments} from "./Deployments.sol";
import {VaultInvestor} from "./VaultInvestor.sol";

import {IAsyncVault} from "../../src/vaults/interfaces/IAsyncVault.sol";

import "forge-std/Script.sol";

interface IMintableERC20 {
    function mint(address to, uint256 amount) external;
}

/// @notice Deploys a VaultInvestor and drives its owner-only calls. The investor is passed to each call, so one
///         pool serves as many investors as there are owners.
///
///         forge script script/sepolia/Investor.s.sol --sig 'deploy(address)' <owner> --rpc-url sepolia \
///             --private-key $KEY --broadcast
///
///         fund(investor, amount) mints the pool's USDC to it, from anyone, at most 1,000,000 USDC (1e12) a call.
///         The rest are signed by the owner:
///         requestDeposit(investor, assets) / claimDeposit(investor) / requestRedeem(investor, shares) /
///         claimRedeem(investor)
contract Investor is PoolContext {
    function deploy(address owner) external {
        _load();

        vm.startBroadcast();
        VaultInvestor investor = new VaultInvestor(owner);
        vm.stopBroadcast();

        console.log("VaultInvestor %s owned by %s", address(investor), owner);
        if (vm.isContext(VmSafe.ForgeContext.ScriptBroadcast) || vm.isContext(VmSafe.ForgeContext.ScriptResume)) {
            Deployments.write(
                Deployments.investorPath(id),
                string.concat(
                    "{\"investor\":\"", vm.toString(address(investor)), "\",\"owner\":\"", vm.toString(owner), "\"}"
                )
            );
        }
    }

    function fund(address investor, uint256 amount) external {
        _load();

        vm.startBroadcast();
        IMintableERC20(usdc).mint(investor, amount);
        vm.stopBroadcast();
    }

    function requestDeposit(address investor, uint256 assets) external {
        _load();
        vm.startBroadcast();
        VaultInvestor(investor).requestDeposit(IAsyncVault(vault), assets);
        vm.stopBroadcast();
    }

    function claimDeposit(address investor) external {
        _load();
        vm.startBroadcast();
        VaultInvestor(investor).claimDeposit(IAsyncVault(vault));
        vm.stopBroadcast();
    }

    function requestRedeem(address investor, uint256 shares) external {
        _load();
        vm.startBroadcast();
        VaultInvestor(investor).requestRedeem(IAsyncVault(vault), shares);
        vm.stopBroadcast();
    }

    function claimRedeem(address investor) external {
        _load();
        vm.startBroadcast();
        VaultInvestor(investor).claimRedeem(IAsyncVault(vault));
        vm.stopBroadcast();
    }
}

// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {MockUSDC} from "./MockUSDC.sol";
import {Deployments} from "./Deployments.sol";

import "forge-std/Script.sol";

/// @notice Deploys the mock USDC once and records it in deployments/sepolia-usdc.json. Running it again
///         finds the record and deploys nothing, as long as there is code at the recorded address: the record is
///         written before the broadcast lands, so one whose broadcast failed does not count.
///
///         forge script script/sepolia/DeployUSDC.s.sol --rpc-url sepolia --private-key $PRIVATE_KEY --broadcast
contract DeployUSDC is Script {
    function run() external {
        if (Deployments.exists(Deployments.USDC_PATH)) {
            address recorded = Deployments.readAddress(Deployments.USDC_PATH, "usdc");
            if (recorded.code.length > 0) {
                console.log("Mock USDC already deployed at %s", recorded);
                return;
            }
        }

        vm.startBroadcast();
        MockUSDC usdc = new MockUSDC();
        vm.stopBroadcast();

        if (vm.isContext(VmSafe.ForgeContext.ScriptBroadcast) || vm.isContext(VmSafe.ForgeContext.ScriptResume)) {
            Deployments.write(
                Deployments.USDC_PATH,
                string.concat(
                    "{\"chainId\":", vm.toString(block.chainid), ",\"usdc\":\"", vm.toString(address(usdc)), "\"}"
                )
            );
        }
        console.log("Mock USDC deployed at %s", address(usdc));
    }
}

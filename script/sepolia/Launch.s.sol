// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {Deployments} from "./Deployments.sol";

import {ISafe} from "../../src/admin/interfaces/ISafe.sol";

import {DeployPhase} from "../deploy/GatedDeployer.s.sol";
import {DeployerInput, FullDeployer, noAdaptersInput, defaultTxLimits} from "../deploy/FullDeployer.s.sol";

import {VmSafe} from "forge-std/Vm.sol";
import {console} from "forge-std/console.sol";

/// @notice Deploys a standalone protocol, hub and spoke on one chain with no adapters, in the two runs a gated
///         deployment takes. The signer is everything: the namespace, the only executor, the protocol safe and
///         the ops safe. Nobody else holds a role, so a wrong signer is a wrong admin, which cannot be undone.
///
///         DEPLOYMENT_ID     isolates the deployment's addresses from every other one in the namespace
///         CENTRIFUGE_ID     defaults to 11155
///
///         forge script script/sepolia/Launch.s.sol --sig 'commit()' --rpc-url sepolia --private-key $PRIVATE_KEY --broadcast
///         forge script script/sepolia/Launch.s.sol --sig 'deploy()' --rpc-url sepolia --private-key $PRIVATE_KEY --broadcast --slow
contract Launch is FullDeployer {
    function commit() external {
        (DeployerInput memory input, address[] memory executors) = _input();

        vm.startBroadcast();
        deployFull(input, DeployPhase.Commit, msg.sender, executors);
        vm.stopBroadcast();
    }

    function deploy() external {
        (DeployerInput memory input, address[] memory executors) = _input();

        vm.startBroadcast();
        deployFull(input, DeployPhase.Deploy, msg.sender, executors);
        vm.stopBroadcast();

        _record(input);
    }

    function _input() internal view returns (DeployerInput memory input, address[] memory executors) {
        executors = new address[](1);
        executors[0] = msg.sender;

        input = DeployerInput({
            centrifugeId: uint16(vm.envOr("CENTRIFUGE_ID", uint256(11155))),
            deploymentId: vm.envString("DEPLOYMENT_ID"),
            txLimits: defaultTxLimits(),
            protocolSafe: ISafe(msg.sender),
            opsSafe: ISafe(msg.sender),
            delay: 0,
            adapters: noAdaptersInput()
        });

        console.log("Namespace, executor, protocol safe and ops safe  %s", msg.sender);
        console.log("Centrifuge id                                    %s", input.centrifugeId);
    }

    function _record(DeployerInput memory input) internal {
        if (!vm.isContext(VmSafe.ForgeContext.ScriptBroadcast) && !vm.isContext(VmSafe.ForgeContext.ScriptResume)) {
            return;
        }

        Deployments.write(
            Deployments.protocolPath(input.deploymentId),
            string.concat(
                "{\"chainId\":",
                vm.toString(block.chainid),
                ",\"centrifugeId\":",
                vm.toString(input.centrifugeId),
                ",\"deploymentId\":\"",
                input.deploymentId,
                "\",\"namespace\":\"",
                vm.toString(msg.sender),
                "\",\"protocolAdmin\":\"",
                vm.toString(address(input.protocolSafe)),
                "\",\"contracts\":",
                registeredContractsJson(),
                "}"
            )
        );
    }
}

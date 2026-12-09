// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {VmSafe} from "forge-std/Vm.sol";

/// @notice Where script/sepolia keeps what it deployed, so that each script reads the addresses of the one
///         before it back instead of being handed them. The protocol, pool and investor records live under
///         one directory per deployment id; the mock USDC is shared by every deployment, so that a protocol
///         redeployed under a new id keeps the token it already has.
library Deployments {
    VmSafe private constant vm = VmSafe(address(uint160(uint256(keccak256("hevm cheat code")))));

    string internal constant USDC_PATH = "deployments/sepolia-usdc.json";

    function protocolPath(string memory deploymentId) internal pure returns (string memory) {
        return string.concat(_dir(deploymentId), "/protocol.json");
    }

    function poolPath(string memory deploymentId) internal pure returns (string memory) {
        return string.concat(_dir(deploymentId), "/pool.json");
    }

    function investorPath(string memory deploymentId) internal pure returns (string memory) {
        return string.concat(_dir(deploymentId), "/investor.json");
    }

    function protocolAddress(string memory deploymentId, string memory name) internal view returns (address) {
        return readAddress(protocolPath(deploymentId), string.concat("contracts.", name, ".address"));
    }

    function readAddress(string memory path, string memory key) internal view returns (address) {
        return vm.parseJsonAddress(vm.readFile(path), string.concat(".", key));
    }

    function exists(string memory path) internal returns (bool) {
        return vm.exists(path);
    }

    function write(string memory path, string memory json) internal {
        vm.createDir("deployments", true);
        vm.createDir(_parent(path), true);
        vm.writeFile(path, json);
    }

    function _dir(string memory deploymentId) private pure returns (string memory) {
        return string.concat("deployments/sepolia-", deploymentId);
    }

    function _parent(string memory path) private pure returns (string memory) {
        bytes memory raw = bytes(path);
        uint256 end = raw.length;
        while (end > 0 && raw[end - 1] != "/") end--;
        if (end == 0) return ".";

        bytes memory parent = new bytes(end - 1);
        for (uint256 i; i < parent.length; i++) {
            parent[i] = raw[i];
        }
        return string(parent);
    }
}

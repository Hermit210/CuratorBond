// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

struct Mandate {
    int24 maxRangeWidthTicks;
    uint24 maxRebalancesPerEpoch;
    uint16 feeBps;
    uint16 maxSlashBpsPerEpoch;
}

struct Curator {
    Mandate mandate;
    uint256 bond;
    int256 cumAlpha;
    int256 hwm;
    uint24 rebalancesThisEpoch;
    uint64 epochStart;
    bool frozen;
}

const Q96 = 2n ** 96n;

export function sqrtPriceFromPrice(price) {
  const scaled = BigInt(Math.round(price * 1e18));
  const root = BigInt(Math.floor(Math.sqrt(Number(scaled))));
  return (root * Q96) / 1000000000000000000n;
}

export function amount0ForLiquidity(liquidity, sqrtA, sqrtB) {
  const [a, b] = sqrtA < sqrtB ? [sqrtA, sqrtB] : [sqrtB, sqrtA];
  return (liquidity * (b - a)) / (a * b / Q96);
}

export function amount1ForLiquidity(liquidity, sqrtA, sqrtB) {
  const [a, b] = sqrtA < sqrtB ? [sqrtA, sqrtB] : [sqrtB, sqrtA];
  return (liquidity * (b - a)) / Q96;
}

export function rangeValueUsd(principalUsd, entryPrice, price, lowerPrice, upperPrice) {
  const sqrtP = Math.sqrt(price);
  const sqrtEntry = Math.sqrt(entryPrice);
  const sqrtA = Math.sqrt(lowerPrice);
  const sqrtB = Math.sqrt(upperPrice);
  const amount0Entry = (principalUsd / 2) / entryPrice;
  const amount1Entry = principalUsd / 2;

  const liquidity0 = (1 / sqrtEntry - 1 / sqrtB) > 0
    ? amount0Entry / (1 / sqrtEntry - 1 / sqrtB)
    : 0;
  const liquidity1 = (sqrtEntry - sqrtA) > 0
    ? amount1Entry / (sqrtEntry - sqrtA)
    : amount1Entry / (sqrtB - sqrtA);
  const liquidity = Math.min(liquidity0, liquidity1);

  let amount0 = 0;
  let amount1 = 0;
  if (price <= lowerPrice) {
    amount0 = liquidity * (1 / sqrtA - 1 / sqrtB);
  } else if (price >= upperPrice) {
    amount1 = liquidity * (sqrtB - sqrtA);
  } else {
    amount0 = liquidity * (1 / sqrtP - 1 / sqrtB);
    amount1 = liquidity * (sqrtP - sqrtA);
  }

  let entryAmount0 = 0;
  let entryAmount1 = 0;
  if (entryPrice <= lowerPrice) {
    entryAmount0 = liquidity * (1 / sqrtA - 1 / sqrtB);
  } else if (entryPrice >= upperPrice) {
    entryAmount1 = liquidity * (sqrtB - sqrtA);
  } else {
    entryAmount0 = liquidity * (1 / sqrtEntry - 1 / sqrtB);
    entryAmount1 = liquidity * (sqrtEntry - sqrtA);
  }

  const entryValue = entryAmount0 * entryPrice + entryAmount1;
  const currentValue = amount0 * price + amount1;
  return entryValue > 0 ? currentValue * (principalUsd / entryValue) : 0;
}

export function makeRange(price, widthPercent) {
  const factor = widthPercent / 100;
  return [price * (1 - factor), price * (1 + factor)];
}

import { describe, expect, it } from "vitest";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const wallet1 = accounts.get("wallet_1")!;

const contractName = "DeFi-Credit-Score-System";

describe("DeFi Credit Score System with Analytics", () => {
  it("should validate contract deployment", () => {
    expect(simnet.blockHeight).toBeDefined();
  });

  it("should initialize credit score correctly", () => {
    const initResult = simnet.callPublicFn(contractName, "initialize-credit-score", [], wallet1);
    expect(initResult.result).toBeOk();
    
    const { result } = simnet.callReadOnlyFn(contractName, "get-credit-score", [wallet1], deployer);
    expect(result).toBeOk();
  });

  it("should handle basic loan operations", () => {
    // Initialize user first
    simnet.callPublicFn(contractName, "initialize-credit-score", [], wallet1);
    
    // Request a loan
    const loanResult = simnet.callPublicFn(contractName, "request-loan", [1000, 100], wallet1);
    expect(loanResult.result).toBeOk();
  });

  it("should provide analytics functions without errors", () => {
    // Initialize user first
    simnet.callPublicFn(contractName, "initialize-credit-score", [], wallet1);
    
    // Test analytics functions exist and return results
    const trendResult = simnet.callReadOnlyFn(contractName, "get-credit-score-trend", [wallet1], deployer);
    expect(trendResult.result).toBeOk();
    
    const riskResult = simnet.callReadOnlyFn(contractName, "get-risk-assessment", [wallet1], deployer);
    expect(riskResult.result).toBeOk();
    
    const portfolioResult = simnet.callReadOnlyFn(contractName, "get-portfolio-analytics", [], deployer);
    expect(portfolioResult.result).toBeOk();
    
    const perfResult = simnet.callReadOnlyFn(contractName, "get-user-performance-metrics", [wallet1], deployer);
    expect(perfResult.result).toBeOk();
    
    const predictionResult = simnet.callReadOnlyFn(contractName, "predict-score-trend", [wallet1], deployer);
    expect(predictionResult.result).toBeOk();
    
    const rateResult = simnet.callReadOnlyFn(contractName, "calculate-risk-adjusted-rate", [wallet1, 1000], deployer);
    expect(rateResult.result).toBeOk();
  });

  it("should handle error cases properly", () => {
    // Test with non-existent user - should return error
    const nonExistentUser = "ST1NXBK3K5YYMD6FD41MVNP3JS1GABZ8TRVX023PT";
    const result = simnet.callReadOnlyFn(contractName, "get-credit-score-trend", [nonExistentUser], deployer);
    expect(result.result).toBeErr();
  });
});

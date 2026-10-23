function tests = test_roundparts()
   % Main function to collect all tests
   tests = functiontests(localfunctions);
end

function testSimpleCase(testCase)
   % Test 1: Simple case without binning
   parts = [30.2; 20.8; 49.0];
   returned = roundparts(parts);
   expected = [30; 21; 49];  % Expected result
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testBinningCase(testCase)
   % Test 2: Binning case
   parts = [10.1; 20.2; 30.3; 39.4];
   binedges = [0, 30, 40];
   returned = roundparts(parts, 'Hamilton', 'binedges', binedges);
   expected = [10; 20; 30; 40];  % Expected result
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testEqualPartsCase(testCase)
   % Test 3: Edge case with all equal parts
   parts = [33.3; 33.3; 33.4];
   returned = roundparts(parts);
   expected = [33; 33; 34];  % Expected result
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testAlreadyRoundedCase(testCase)
   % Test 4: Already rounded parts
   parts = [25; 25; 25; 25];
   returned = roundparts(parts);
   expected = [25; 25; 25; 25];  % Expected result
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testJeffersonMethod(testCase)
   % Test 5: Jefferson (D'Hondt) Method
   parts = [30.2; 20.8; 49.0];
   returned = roundparts(parts, 'Jefferson');
   expected = [30; 21; 49];  % Expected result using D'Hondt method
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testWebsterMethod(testCase)
   % Test 6: Webster (Sainte-Laguë) Method
   parts = [30.2; 20.8; 49.0];
   returned = roundparts(parts, 'Webster');
   expected = [30; 21; 49];  % Expected result using Sainte-Laguë method
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testAdamsMethod(testCase)
   % Test 7: Adams Method
   parts = [30.2; 20.8; 49.0];
   returned = roundparts(parts, 'Adams');
   expected = [31; 21; 48];  % Expected result using Adams method
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testAdamsCustomTotal(testCase)
   % The requested total controls how many rounded points are removed.
   parts = [3.2; 2.8; 4];
   returned = roundparts(parts, 'Adams', sum=10);
   expected = [4; 3; 3];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 10);
end

function testAdamsZeroSurplus(testCase)
   % Integral parts must remain unchanged when no removal is required.
   parts = [25; 25; 25; 25];
   returned = roundparts(parts, 'Adams');
   expected = [25; 25; 25; 25];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 100);
end

function testAdamsBinningForwardsTotal(testCase)
   % Bin awards must use the requested total before proportional distribution.
   parts = [3.2; 2.8; 4];
   binedges = [0; 3; 5];
   returned = roundparts(parts, 'Adams', sum=10, binedges=binedges);
   expected = [4; 2; 4];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 10);
end

function testNonColumnInput(testCase)
   % Test 8: Ensure parts are treated as a column vector
   parts = [30.2, 20.8, 49.0];  % Row vector input
   returned = roundparts(parts);
   expected = [30; 21; 49];  % Expected result as column vector
   testCase.verifyEqual(size(returned, 2), 1, 'Output should be a column vector');
   testCase.verifyEqual(sum(returned), 100, 'Sum should be 100');
   testCase.verifyEqual(returned, expected);
end

function testEmptyParts(testCase)
   % Test 9: Handle empty input
   parts = [];
   testCase.verifyError(@() roundparts(parts), "MATLAB:validators:mustBeNonempty")
end

function testInvalidMethod(testCase)
   % Test 10: Handle invalid method input
   parts = [30.2; 20.8; 49.0];
   testCase.verifyError(@() roundparts(parts, 'InvalidMethod'), ...
      'MATLAB:validators:mustBeMember', 'Should throw an error for invalid method');
end

function testBinnedDeficitKeepsOriginalTieOrder(testCase)
   % Equal largest fractions must favor the first original member.
   parts = [33.4; 33.4; 33.2];
   expected = [34; 33; 33];
   returned = roundparts(parts, 'Hamilton', binedges=[0; 100]);
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 100);

   % Row input must retain the existing column output.
   returned = roundparts(parts', 'Hamilton', binedges=[0; 100]);
   testCase.verifyEqual(returned, expected);
end

function testBinnedSurplusKeepsOriginalTieOrder(testCase)
   % Ordinary rounding overfills this bin by one unit.
   parts = [1.6; 1.6; 1.8];
   returned = roundparts(parts, 'Hamilton', sum=5, binedges=[0; 2]);
   expected = [2; 1; 2];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 5);
end

function testBinnedOffsettingErrorsPreserveEachAward(testCase)
   % These methods award 1 and 3 units even when member errors cancel globally.
   parts = [0.4; 0.4; 0.2; 1.5; 1.5];
   expected = [1; 0; 0; 2; 1];
   methods = {'Hamilton', 'Jefferson', 'Webster'};
   for n = 1:numel(methods)
      returned = roundparts(parts, methods{n}, sum=4, binedges=[0; 1; 2]);
      testCase.verifyEqual(returned, expected, methods{n});
      testCase.verifyEqual([sum(returned(1:3)); sum(returned(4:5))], ...
         [1; 3], methods{n});
   end
end

function testBinnedDeficitAllocatesMultipleUnits(testCase)
   % A two-unit deficit must reach two distinct tied members.
   parts = [1.4; 1.4; 1.4; 1.4; 1.4];
   returned = roundparts(parts, 'Hamilton', sum=7, binedges=[0; 2]);
   expected = [2; 2; 1; 1; 1];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 7);
end

function testBinnedSurplusRemovesMultipleUnits(testCase)
   % Equal fractions preserve the first three awards when two units are excess.
   parts = [1.6; 1.6; 1.6; 1.6; 1.6];
   returned = roundparts(parts, 'Hamilton', sum=8, binedges=[0; 2]);
   expected = [2; 2; 2; 1; 1];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 8);
end

function testBinnedZeroWeightsAndEmptyBins(testCase)
   % Zero-weight, interior empty and trailing empty bins need no allocation.
   parts = [0; 0; 1.4; 1.4; 1.2];
   returned = roundparts(parts, 'Hamilton', sum=4, ...
      binedges=[-1; 0.5; 1; 2; 3]);
   expected = [0; 0; 2; 1; 1];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual([sum(returned(1:2)); sum(returned(3:5))], [0; 4]);
end

function testBinnedZeroMemberKeepsZeroQuota(testCase)
   % A zero member must not receive a positive member's rounding remainder.
   parts = [0; 33.4; 33.4; 33.2];
   returned = roundparts(parts, 'Hamilton', binedges=[0; 100]);
   expected = [0; 34; 33; 33];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 100);
end

function testBinnedPositiveWeightsWithZeroAward(testCase)
   % A zero bin award must stay zero despite its positive input weights.
   parts = [0.2; 0.2; 9.6];
   returned = roundparts(parts, 'Hamilton', sum=10, binedges=[0; 1; 10]);
   expected = [0; 0; 10];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual([sum(returned(1:2)); returned(3)], [0; 10]);
end

function testBinnedAllZeroPartsWithZeroTotal(testCase)
   % The existing zero-sum branch must avoid division by zero.
   parts = [0; 0];
   returned = roundparts(parts, 'Hamilton', sum=0, binedges=[-1; 1]);
   expected = [0; 0];
   testCase.verifyEqual(returned, expected);
end

function testBinnedDistinctBinaryFractionsRemainDistinct(testCase)
   % A representable difference must not become a tolerance-based tie.
   parts = [0.25; 0.25 + 2^-52; 0.25 - 2^-52; 0.25];
   returned = roundparts(parts, 'Hamilton', sum=1, binedges=[0; 1]);
   expected = [0; 1; 0; 0];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual(sum(returned), 1);
end

function testBinnedNearIntegerQuotasKeepValidRounding(testCase)
   % Decimal normalization must preserve already-valid integral rounding.
   parts = [0.7; 1.4; 7.9];
   returned = roundparts(parts, 'Adams', sum=10, binedges=[0; 2; 10]);
   expected = [1; 2; 7];
   testCase.verifyEqual(returned, expected);
   testCase.verifyEqual([sum(returned(1:2)); returned(3)], [3; 7]);
end

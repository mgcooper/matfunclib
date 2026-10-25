classdef testModelfit < matlab.unittest.TestCase
   %TESTMODELFIT Verify the eleven written models and their objectives.
   %
   % Direct fixtures use literal equations with known coefficients.
   % Noisy transformed expectations were calculated before implementation
   % with scalar straight-line regression formulas, without MATLAB solvers.
   % The execution evidence retains that independent numerical receipt.

   properties (TestParameter)
      % Each model is a separate result in the saved native test report.
      directModel = {'linear', 'quadratic', 'originline', 'trig', ...
         'trigoffset', 'plane', 'general2nd', 'right'}
      transformedModel = {'exponential', 'power', 'satgrowth'}
      orientation = {'column', 'row'}

      % These public failures distinguish unsupported options from bad data.
      badOption = struct( ...
         'poly', {{'modeltype', 'poly', 'UnsupportedModel'}}, ...
         'abline', {{'modeltype', 'abline', 'UnsupportedModel'}}, ...
         'unknownModel', {{'modeltype', 'gaussian', 'UnsupportedModel'}}, ...
         'nonscalarModel', {{'modeltype', ["linear" "power"], ...
            'InvalidOption'}}, ...
         'missingModel', {{'modeltype', string(missing), 'InvalidOption'}}, ...
         'numericModel', {{'modeltype', 1, 'InvalidOption'}}, ...
         'method', {{'fitmethod', 'wls', 'UnsupportedOption'}}, ...
         'pick', {{'pickmethod', 'manual', 'UnsupportedOption'}}, ...
         'axes', {{'useax', 'current', 'UnsupportedOption'}}, ...
         'reference', {{'refpoints', 0, 'UnsupportedOption'}}, ...
         'referenceVector', {{'refpoints', [NaN NaN], ...
            'UnsupportedOption'}}, ...
         'nonunitWeights', {{'weights', [1 2 1], 'UnsupportedWeights'}}, ...
         'zeroWeights', {{'weights', 0, 'UnsupportedWeights'}}, ...
         'nanWeights', {{'weights', NaN, 'InvalidWeights'}}, ...
         'complexWeights', {{'weights', 1i, 'InvalidWeights'}}, ...
         'emptyWeights', {{'weights', [], 'InvalidWeights'}}, ...
         'matrixWeights', {{'weights', ones(2), 'InvalidWeights'}}, ...
         'weightsLength', {{'weights', [1 1], 'InvalidWeights'}})
   end

   methods (TestClassSetup)
      function addFitterToPath(testCase)
         %ADDFITTERTOPATH Limit this suite to the library and demo entries.
         import matlab.unittest.fixtures.PathFixture
         folder = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture(fullfile(folder, 'fitCurveData')));
         testCase.applyFixture(PathFixture(fullfile(folder, 'demos')));
      end
   end

   methods (TestMethodSetup)
      function preserveFigures(testCase)
         %PRESERVEFIGURES Close only figures created by a failing test.
         before = findall(groot, 'Type', 'figure');
         testCase.addTeardown(@() close(setdiff( ...
            findall(groot, 'Type', 'figure'), before)));
      end
   end

   methods (Test)
      function defaultFitIsPopulatedAndFigureFree(testCase)
         %DEFAULTFITISPOPULATEDANDFIGUREFREE Exercise the public default call.
         before = findall(groot, 'Type', 'figure');
         originalPath = path;
         returned = modelfit(1:4, [3 5 7 9]);
         testCase.verifyEqual(returned.modeltype, 'linear');
         testCase.verifyEqual(returned.fitmethod, 'ols');
         testCase.verifyEqual(returned.coefs, [2; 1], 'AbsTol', 1e-12);
         testCase.verifyEqual(returned.yhat, [3; 5; 7; 9], 'AbsTol', 1e-12);
         testCase.verifyEqual(returned.residuals, zeros(4, 1), ...
            'AbsTol', 1e-12);
         testCase.verifyEqual(returned.weights, ones(4, 1));
         testCase.verifyEqual(returned.stats.SSE, 0, 'AbsTol', 1e-24);
         testCase.verifyEqual(returned.stats.SST, 20);
         testCase.verifyEqual(returned.stats.R2, 1, 'AbsTol', 1e-12);
         testCase.verifyEqual(returned.objective.scale, 'identity');
         testCase.verifyEqual(returned.predict(5), 11, 'AbsTol', 1e-12);
         testCase.verifyEqual(findall(groot, 'Type', 'figure'), before);
         testCase.verifyEqual(path, originalPath);
      end

      function directModelsRecoverLiteralEquations(testCase, directModel)
         %DIRECTMODELSRECOVERLITERALEQUATIONS Keep coefficient order visible.
         expected = testModelfit.directFixture(directModel);
         returned = modelfit(expected.x, expected.y, 'modeltype', directModel);
         testCase.verifyEqual(returned.coefs, expected.coefs, ...
            'AbsTol', 2e-11);
         testCase.verifyEqual(returned.yhat, expected.y, 'AbsTol', 2e-11);
         testCase.verifyEqual(returned.predict(expected.newx), ...
            expected.newy, 'AbsTol', 2e-11);
         testCase.verifyEqual(returned.objective.scale, 'identity');
         testCase.verifyLessThan(returned.objective.SSE, 1e-20);
         testCase.verifySize(returned.coefs, size(expected.coefs));
         testCase.verifySize(returned.residuals, size(expected.y));
      end

      function vectorOrientationUsesColumnOutputs(testCase, orientation)
         %VECTORORIENTATIONUSESCOLUMNOUTPUTS Orientation does not change a fit.
         x = [0; 1; 2];
         y = [1; 3; 5];
         if strcmp(orientation, 'row')
            x = x';
            y = y';
         end
         returned = modelfit(x, y);
         testCase.verifyEqual(returned.coefs, [2; 1], 'AbsTol', 1e-12);
         testCase.verifySize(returned.yhat, [3 1]);
         testCase.verifySize(returned.weights, [3 1]);
         testCase.verifyEqual(returned.predict([3 4]), [7; 9], ...
            'AbsTol', 1e-12);
      end

      function noisyTransformedObjectives(testCase, transformedModel)
         %NOISYTRANSFORMEDOBJECTIVES Reject an unintended original-y fit.
         expected = testModelfit.transformedFixture(transformedModel);
         returned = modelfit(expected.x, expected.y, ...
            'modeltype', transformedModel);
         testCase.verifyEqual(returned.coefs, expected.coefs, ...
            'AbsTol', 2e-12);
         testCase.verifyEqual(returned.yhat, expected.yhat, 'AbsTol', 2e-12);
         testCase.verifyEqual(returned.predict([0.5; 2.5]), ...
            expected.newy, 'AbsTol', 2e-12);
         testCase.verifyEqual(returned.objective.scale, expected.scale);
         testCase.verifyEqual(returned.objective.SSE, expected.objectiveSSE, ...
            'AbsTol', 2e-13);
         testCase.verifyEqual(returned.stats.SSE, expected.SSE, ...
            'AbsTol', 2e-12);
         testCase.verifyEqual(returned.stats.SST, expected.SST, ...
            'AbsTol', 2e-13);
         testCase.verifyEqual(returned.stats.R2, expected.R2, ...
            'AbsTol', 2e-13);
         testCase.verifyEqual(returned.residuals, ...
            expected.y - expected.yhat, 'AbsTol', 2e-12);

         % A nonzero original-y derivative proves this is a different loss.
         derivative = sum(returned.residuals.*returned.yhat/returned.coefs(1));
         testCase.verifyGreaterThan(abs(derivative), 1e-8);
      end

      function unitWeightsAndCaseInsensitiveOptions(testCase)
         %UNITWEIGHTSANDCASEINSENSITIVEOPTIONS Exercise every accepted control.
         expected = modelfit([1; 2; 4], [2; 5; 8]);
         returned = modelfit([1; 2; 4], [2; 5; 8], ...
            'MODELTYPE', "LINEAR", 'FITMETHOD', 'OLS', ...
            'PICKMETHOD', 'AUTO', 'WEIGHTS', [1 1 1], ...
            'USEAX', 'NONE', 'REFPOINTS', NaN);
         scalar = modelfit([1; 2; 4], [2; 5; 8], 'weights', 1);
         testCase.verifyEqual(returned.coefs, expected.coefs);
         testCase.verifyEqual(scalar.coefs, expected.coefs);
         testCase.verifyEqual(returned.weights, ones(3, 1));
         testCase.verifyEqual(scalar.weights, ones(3, 1));
      end

      function constantResponseHasUndefinedR2(testCase)
         %CONSTANTRESPONSEHASUNDEFINEDR2 Preserve SSE when SST vanishes.
         returned = modelfit([0; 1; 2], [4; 4; 4]);
         testCase.verifyEqual(returned.stats.SST, 0);
         testCase.verifyTrue(isnan(returned.stats.R2));
         testCase.verifyLessThan(returned.stats.SSE, 1e-25);
         testCase.verifyEqual(returned.yhat, [4; 4; 4], 'AbsTol', 1e-12);
      end

      function unsupportedOptionsFail(testCase, badOption)
         %UNSUPPORTEDOPTIONSFAIL Do not accept a control that has no effect.
         testCase.verifyError(@() modelfit([1; 2; 3], [2; 4; 5], ...
            badOption{1}, badOption{2}), ['modelfit:' badOption{3}]);
      end

      function unknownAndPartialParameterNamesFail(testCase)
         %UNKNOWNANDPARTIALPARAMETERNAMESFAIL Reject unused parameter names.
         testCase.verifyError(@() modelfit(1:3, 2:4, 'other', 1), ...
            'MATLAB:InputParser:UnmatchedParameter');
         testCase.verifyError(@() modelfit(1:3, 2:4, 'model', 'linear'), ...
            'MATLAB:InputParser:UnmatchedParameter');
      end

      function invalidDataAndShapesFail(testCase)
         %INVALIDDATAANDSHAPESFAIL No grid inference or multiple responses.
         invalid = {[], 'x', [1 NaN], [1 Inf], [1 2i], ones(2, 2, 2)};
         for k = 1:numel(invalid)
            testCase.verifyError(@() modelfit(invalid{k}, [1 2]), ...
               'modelfit:InvalidData');
         end
         testCase.verifyError(@() modelfit(1:3, [1 NaN 3]), ...
            'modelfit:InvalidData');
         testCase.verifyError(@() modelfit(ones(2), [1; 2]), ...
            'modelfit:InvalidShape');
         testCase.verifyError(@() modelfit(1:4, ones(2)), ...
            'modelfit:InvalidShape');
         testCase.verifyError(@() modelfit(1:3, [1; 2]), ...
            'modelfit:InvalidShape');
         testCase.verifyError(@() modelfit((1:3)', [1; 2; 3], ...
            'modeltype', 'plane'), 'modelfit:InvalidShape');
      end

      function rankDeficiencyFailsBeforeSolving(testCase)
         %RANKDEFICIENCYFAILSBEFORESOLVING Coefficients must be identifiable.
         testCase.verifyError(@() modelfit([1; 1; 1], [1; 2; 3]), ...
            'modelfit:RankDeficient');
         testCase.verifyError(@() modelfit([1; 2], [1; 4], ...
            'modeltype', 'quadratic'), 'modelfit:RankDeficient');
         testCase.verifyError(@() modelfit(zeros(8, 2), (1:8)', ...
            'modeltype', 'right'), 'modelfit:RankDeficient');
         testCase.verifyError(@() modelfit([1; 1], [2; 3], ...
            'modeltype', 'exponential'), 'modelfit:RankDeficient');
      end

      function transformDomainsFail(testCase)
         %TRANSFORMDOMAINSFAIL Avoid logarithms or reciprocals outside domain.
         testCase.verifyError(@() modelfit([0; 1], [0; 2], ...
            'modeltype', 'exponential'), 'modelfit:TransformDomain');
         testCase.verifyError(@() modelfit([0; 1], [1; 2], ...
            'modeltype', 'power'), 'modelfit:TransformDomain');
         testCase.verifyError(@() modelfit([1; 2], [-1; 2], ...
            'modeltype', 'power'), 'modelfit:TransformDomain');
         testCase.verifyError(@() modelfit([0; 1], [1; 2], ...
            'modeltype', 'satgrowth'), 'modelfit:TransformDomain');
         testCase.verifyError(@() modelfit([1; 2], [0; 2], ...
            'modeltype', 'satgrowth'), 'modelfit:TransformDomain');
      end

      function saturationSingularitiesFail(testCase)
         %SATURATIONSINGULARITIESFAIL Reciprocal fits must map to finite F.
         testCase.verifyError(@() modelfit([-8; -4], ...
            [-8; -4], 'modeltype', 'satgrowth'), ...
            'modelfit:SingularSaturation');
         fit = modelfit([1; 2; 3; 5], [1; 1.5; 1.8; 2.1], ...
            'modeltype', 'satgrowth');
         testCase.verifyError(@() fit.predict(-fit.coefs(2)), ...
            'modelfit:SingularSaturation');
      end

      function finiteNonzeroSaturationTermsRemainValid(testCase)
         %FINITENONZEROSATURATIONTERMSREMAINVALID Do not add a tolerance domain.
         returned = modelfit([-1; 1], [-1 - eps; 1], 'modeltype', 'satgrowth');
         testCase.verifyTrue(all(isfinite(returned.coefs)));
         testCase.verifyGreaterThan(abs(returned.coefs(1)), 1e15);
         testCase.verifyEqual(returned.yhat, [-1 - eps; 1], 'AbsTol', 1e-12);

         % One representable step from the pole has a finite nonzero divisor.
         newx = -returned.coefs(2) + eps(abs(returned.coefs(2)));
         testCase.verifyTrue(isfinite(returned.predict(newx)));
      end

      function predictionInputsAreValidated(testCase)
         %PREDICTIONINPUTSAREVALIDATED New data obey the selected model rules.
         linear = modelfit(1:3, 2:4);
         plane = modelfit([0 0; 1 0; 0 1], [1; 2; 3], 'modeltype', 'plane');
         power = modelfit([1; 2; 4], [2; 4; 8], 'modeltype', 'power');
         saturation = modelfit([1; 2; 3], [1; 1.5; 1.8], ...
            'modeltype', 'satgrowth');
         testCase.verifyError(@() linear.predict(Inf), 'modelfit:InvalidData');
         testCase.verifyError(@() linear.predict(ones(2)), ...
            'modelfit:InvalidShape');
         testCase.verifyError(@() plane.predict([1; 2]), ...
            'modelfit:InvalidShape');
         testCase.verifyError(@() power.predict(-1), ...
            'modelfit:TransformDomain');
         testCase.verifyError(@() saturation.predict(0), ...
            'modelfit:TransformDomain');
      end

      function finiteInputsCannotProduceNonfiniteResults(testCase)
         %FINITEINPUTSCANNOTPRODUCENONFINITERESULTS Reject arithmetic overflow.
         testCase.verifyError(@() modelfit([1e200; 2e200; 3e200], ...
            [1; 2; 3], 'modeltype', 'quadratic'), ...
            'modelfit:NonfiniteResult');
         testCase.verifyError(@() modelfit([realmin/100; 1], [1; 2], ...
            'modeltype', 'satgrowth'), 'modelfit:NonfiniteResult');
         testCase.verifyError(@() modelfit([1; 2], [realmin/100; 1], ...
            'modeltype', 'satgrowth'), 'modelfit:NonfiniteResult');
         testCase.verifyError(@() modelfit([0; 1], [1e200; 2e200]), ...
            'modelfit:NonfiniteResult');
         testCase.verifyError(@() modelfit([1000; 1001], [1; exp(-1)], ...
            'modeltype', 'exponential'), 'modelfit:NonfiniteResult');
         testCase.verifyError(@() modelfit([1e200; 1e201; 1e202], ...
            [1e-250; sqrt(10)*1e-250; 1e-249], 'modeltype', 'power'), ...
            'modelfit:NonfiniteResult');
         fit = modelfit([0; 1; 2], [1; 2; 4], 'modeltype', 'exponential');
         testCase.verifyError(@() fit.predict(1e6), ...
            'modelfit:NonfiniteResult');
      end

      function demoPreservesDataAndHeadlessState(testCase)
         %DEMOPRESERVESDATAANDHEADLESSSTATE Keep the source's zero-mass row.
         before = figure('Visible', 'off');
         originalPath = path;
         returned = demo_modelfit(false);
         expected = [ ...
            0.000000 0.005211
            0.113510002 0.158707
            0.227279999 0.31399
            0.340790009 0.474619
            0.455809998 0.636769
            0.569320007 0.77989
            0.683630005 0.936634
            0.797140015 0.999986];
         testCase.verifyEqual(returned.Cantilever, expected);
         testCase.verifyEqual(returned.Force, expected(:, 1)*9.81);
         testCase.verifyEqual(returned.Displ, expected(:, 2)*2.54/100);
         testCase.verifyEqual(returned.positiveRows, (2:8)');
         testCase.verifySize(returned.fits.exponential.yhat, [8 1]);
         testCase.verifySize(returned.fits.power.yhat, [7 1]);
         testCase.verifySize(returned.fits.satgrowth.yhat, [7 1]);
         testCase.verifyFalse(isgraphics(returned.figure));
         testCase.verifyTrue(isgraphics(before));
         testCase.verifyEqual(get(groot, 'CurrentFigure'), before);
         testCase.verifyEqual(path, originalPath);
      end

      function demoShowsModelsAndUnits(testCase)
         %DEMOSHOWSMODELSANDUNITS Inspect actual plotted data and labels.
         returned = demo_modelfit(true);
         axesList = findall(returned.figure, 'Type', 'axes');
         testCase.verifyNumElements(axesList, 2);
         for k = 1:numel(axesList)
            testCase.verifyEqual(axesList(k).XLabel.String, 'Force (N)');
            testCase.verifyEqual(axesList(k).YLabel.String, 'Displacement (m)');
         end
         lines = findall(returned.figure, 'Type', 'line');
         labels = string({lines.DisplayName});
         expected = ["linear" "quadratic" "exponential" "power" "satgrowth"];
         testCase.verifyTrue(all(ismember(expected, labels)));
         testCase.verifyTrue(any(contains(labels, 'Zero-mass row excluded')));
         for k = 1:numel(lines)
            testCase.verifyTrue(all(isfinite(lines(k).YData)));
         end
      end
   end

   methods (Static, Access = private)
      function fixture = directFixture(model)
         %DIRECTFIXTURE Use frozen literal observations, not a matrix solver.
         switch model
            case 'linear'
               fixture = struct('x', (-2:2)', 'y', [-7; -5; -3; -1; 1], ...
                  'coefs', [2; -3], 'newx', [-3; 0.5], 'newy', [-9; -2]);
            case 'quadratic'
               fixture = struct('x', (-2:2)', 'y', [15; 6; 1; 0; 3], ...
                  'coefs', [2; -3; 1], 'newx', [-3; 0.5], 'newy', [28; 0]);
            case 'originline'
               fixture = struct('x', [-2; -1; 1; 3], 'y', [-8; -4; 4; 12], ...
                  'coefs', 4, 'newx', [-3; 0.5], 'newy', [-12; 2]);
            case 'trig'
               fixture = struct('x', [0; pi/2; pi; 3*pi/2], ...
                  'y', [2; 3; -2; -3], 'coefs', [2; 3], ...
                  'newx', [pi/4; -pi/2], 'newy', [5/sqrt(2); -3]);
            case 'trigoffset'
               fixture = struct('x', [0; pi/2; pi; 3*pi/2], ...
                  'y', [6; 7; 2; 1], 'coefs', [2; 3; 4], ...
                  'newx', [pi/4; -pi/2], 'newy', [4 + 5/sqrt(2); 1]);
            case 'plane'
               fixture = struct('x', [0 0; 1 0; 0 1; 1 1; 2 -1], ...
                  'y', [4; 6; 1; 3; 11], 'coefs', [2; -3; 4], ...
                  'newx', [-1 2; 0.5 -0.5], 'newy', [-4; 6.5]);
            otherwise
               % Fractional x1 separates cos(2*pi*x1) from the polynomial.
               fixture.x = [-0.5 -1; -0.5 0; -0.5 1; 0 -1; 0 0; 0 1; ...
                  0.25 -1; 0.25 0; 0.25 1; 0.5 -1; 0.5 0; 0.5 1];
               fixture.newx = [-0.25 0.5; 0.75 -0.5];
               fixture.newy = [8.0625; 7.0625];
               if strcmp(model, 'general2nd')
                  fixture.y = [3.25; 4.25; 11.25; 4; 6; 14; ...
                     4.5625; 7.0625; 15.5625; 5.25; 8.25; 17.25];
                  fixture.coefs = (1:6)';
               else
                  fixture.y = [-3.75; -2.75; 4.25; 11; 13; 21; ...
                     4.5625; 7.0625; 15.5625; -1.75; 1.25; 10.25];
                  fixture.coefs = (1:7)';
               end
         end
      end

      function fixture = transformedFixture(model)
         %TRANSFORMEDFIXTURE Retain independent pre-implementation numbers.
         switch model
            case 'exponential'
               fixture = struct('x', [0; 1; 2; 3], 'y', [1; 3; 6; 10], ...
                  'coefs', [1.1712878193603733; 0.7600902459542083], ...
                  'yhat', [1.1712878193603733; 2.5047629260166793; ...
                     5.356358370544404; 11.454407399476999], ...
                  'newy', [1.7128334144419255; 7.832873735342243], ...
                  'scale', 'log', 'objectiveSSE', 0.08886294308384488, ...
                  'SSE', 2.804174707330494, 'SST', 46, ...
                  'R2', 0.9390396802754241);
            case 'power'
               fixture = struct('x', [1; 2; 4; 8], 'y', [2; 3; 9; 12], ...
                  'coefs', [1.9105460086999293; 0.9339850002884631], ...
                  'yhat', [1.9105460086999293; 3.6501860513592344; ...
                     6.9738483914365474; 13.32385820953753], ...
                  'newy', [0.9999999999999989; 4.496012393320371], ...
                  'scale', 'log10', 'objectiveSSE', 0.02198847454581762, ...
                  'SSE', 6.288634817785807, 'SST', 69, ...
                  'R2', 0.908860364959626);
            case 'satgrowth'
               fixture = struct('x', [1; 2; 3; 5], 'y', [1; 1.5; 1.8; 2.1], ...
                  'coefs', [2.943114406779657; 1.9385593220338933], ...
                  'yhat', [1.0015501081470803; 1.4945131791285635; ...
                     1.7878378378378372; 2.120839694656487], ...
                  'newy', [0.6034535186794096; 1.6576968973747013], ...
                  'scale', 'reciprocal', ...
                  'objectiveSSE', 0.000044563050717892966, ...
                  'SSE', 0.0006147191003772357, 'SST', 0.6600000000000001, ...
                  'R2', 0.9990686074236709);
         end
      end
   end
end

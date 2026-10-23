function demo = demo_modelfit(visible)
   %DEMO_MODELFIT Compare original and transformed fits to cantilever data.
   %
   % demo = demo_modelfit()
   % demo = demo_modelfit(false)
   %
   % Interactive calls leave one explanatory figure open. Headless calls,
   % or an explicit false input, create an invisible figure and close it.
   % The returned data, fits and prediction curves remain available.
   % This function does not change the MATLAB path or default graphics state.
   %
   % Cantilever observations: applied mass in kg and displacement in inches.
   % PrattWiki, MATLAB:Fitting, Duke University Pratt School of Engineering,
   % EGR 103, BME 153 and EGR 224. The page names no author.
   % https://pundit.pratt.duke.edu/piki/index.php?title=MATLAB:Fitting&oldid=23115
   % These eight rows are a transcription of that revision's Cantilever.dat
   % table, not bytes recovered from the original .dat file.
   %
   % See also: modelfit
   arguments
      visible (1,1) logical = usejava('desktop')
   end

   % Keep the zero-mass observation and the source's unit conversions.
   Cantilever = [ ...
      0.000000 0.005211
      0.113510002 0.158707
      0.227279999 0.31399
      0.340790009 0.474619
      0.455809998 0.636769
      0.569320007 0.77989
      0.683630005 0.936634
      0.797140015 0.999986];
   Force = Cantilever(:, 1)*9.81;
   Displ = Cantilever(:, 2)*2.54/100;
   positiveRows = find(Force > 0);
   names = {'linear', 'quadratic', 'exponential', 'power', 'satgrowth'};
   fits = struct;
   curves = struct;

   % Full-table fits retain row 1. Reciprocal and log-x fits use labelled rows.
   for k = 1:numel(names)
      rows = (1:size(Cantilever, 1))';
      if k > 3
         rows = positiveRows;
      end
      fit = modelfit(Force(rows), Displ(rows), 'modeltype', names{k});
      xmodel = linspace(min(Force(rows)), max(Force(rows)), 100)';
      fits.(names{k}) = fit;
      curves.(names{k}) = [xmodel fit.predict(xmodel)];
      fprintf('%s: %d rows, %s objective SSE %.6g, response SSE %.6g\n', ...
         names{k}, numel(rows), fit.objective.scale, ...
         fit.objective.SSE, fit.stats.SSE);
   end

   % Own one figure so headless cleanup cannot close a caller's figures.
   previousFigure = get(groot, 'CurrentFigure');
   fig = figure('Visible', matlab.lang.OnOffSwitchState(visible), ...
      'Name', 'Cantilever model objectives');
   if ~visible
      cleanup = onCleanup(@() closeOwnedFigure(fig, previousFigure));
   end
   layout = tiledlayout(fig, 1, 2);
   for panel = 1:2
      ax = nexttile(layout);
      plot(ax, Force, Displ, 'ko', 'DisplayName', 'All eight observations');
      hold(ax, 'on');
      if panel == 1
         members = 1:3;
         title(ax, 'Full table: original-y and log-y objectives');
      else
         members = 4:5;
         title(ax, 'Positive-mass rows 2-8: log-log and reciprocal');
         plot(ax, Force(1), Displ(1), 'rx', 'LineWidth', 2, ...
            'DisplayName', 'Zero-mass row excluded from these two fits');
      end
      for k = members
         curve = curves.(names{k});
         plot(ax, curve(:, 1), curve(:, 2), 'DisplayName', names{k});
      end
      xlabel(ax, 'Force (N)');
      ylabel(ax, 'Displacement (m)');
      legend(ax, 'Location', 'best');
      grid(ax, 'on');
   end
   drawnow;
   demo = struct('Cantilever', Cantilever, 'Force', Force, 'Displ', Displ, ...
      'positiveRows', positiveRows, 'fits', fits, 'curves', curves, ...
      'figure', fig);
   if ~visible
      clear cleanup
   end
end

function closeOwnedFigure(fig, previousFigure)
   %CLOSEOWNEDFIGURE Restore the caller's figure selection after headless use.
   if isgraphics(fig)
      close(fig);
   end
   if isgraphics(previousFigure, 'figure')
      set(groot, 'CurrentFigure', previousFigure);
   end
end

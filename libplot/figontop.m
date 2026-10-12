function varargout = figontop( figureHandle, isOnTop )
   %FIGONTOP Set or query the figure's always-on-top state.
   %
   %% INPUT ARGUMENTS:
   %
   % # figureHandle - Matlab's figure handle, scalar
   % # isOnTop      - logical scalar or empty array
   %
   %
   %% USAGE:
   %
   % * figontop( hfigure, true );      - switch on  "always on top"
   % * figontop( hfigure, false );     - switch off "always on top"
   % * figontop( hfigure );            - equal to figontop( hfigure,true);
   % * figontop();                     - equal to figontop( gcf, true);
   % * WasOnTop = figontop(...);       - returns boolean value "if figure WAS on top"
   % * isOnTop = figontop(hfigure,[])  - get "if figure is on top" property
   %
   % Native WindowStyle supports figure and uifigure windows. See:
   % https://www.mathworks.com/help/matlab/ref/matlab.ui.figure.html
   %
   %% LIMITATIONS:
   %
   % * ordinary figure windows require MATLAB R2025a or later
   % * figure must be visible
   % * figure's "WindowStyle" must be "normal" or "alwaysontop"
   %
   %
   % Written by Igor
   % i3v@mail.ru
   %
   % 2013.06.16 - Initial version
   % 2013.06.27 - removed custom "ishandle_scalar" function call
   % 2015.04.17 - adapted for changes in matlab graphics system (since R2014b)
   % 2016.05.21 - another ishg2() checking mechanism
   % 2016.09.24 - fixed IsOnTop vs isOnTop bug
   % 2019.10.27 - link for uifigureOnTop; connected to github; renamed to "demo_"

   %% Parse Inputs

   if ~exist('figureHandle','var'); figureHandle = gcf; end

   assert(...
      isscalar(  figureHandle ) &&...
      ishandle(  figureHandle ) &&...
      strcmp(get(figureHandle,'Type'),'figure'),...
      ...
      'figontop:Bad_figureHandle_input',...
      '%s','Provided figureHandle input is not a figure handle'...
      );

   assert(...
      strcmp('on',get(figureHandle,'Visible')),...
      'figontop:FigInisible',...
      '%s','Figure Must be Visible'...
      );

   % Accept the native on-state so repeated calls can query or disable it.
   style = get(figureHandle, 'WindowStyle');
   assert(...
      any(strcmp(style, {'normal', 'alwaysontop'})),...
      'figontop:FigWrongWindowStyle',...
      '%s','WindowStyle must be normal or alwaysontop'...
      );

   if ~exist('isOnTop','var'); isOnTop=true; end

   assert(...
      islogical( isOnTop ) && ...
      isscalar(  isOnTop ) || ...
      isempty(   isOnTop ),  ...
      ...
      'figontop:Bad_isOnTop_input',...
      '%s','Provided isOnTop input is neither boolean, nor empty'...
      );


   %% Action

   % Change only the window style; an empty flag preserves all figure state.
   wasontop = strcmp(style, 'alwaysontop');
   if ~isempty(isOnTop)
      if isOnTop
         set(figureHandle, 'WindowStyle', 'alwaysontop');
      else
         set(figureHandle, 'WindowStyle', 'normal');
      end
   end

   %% Parse Outputs
   if nargout == 1
      varargout{1} = wasontop;
   end
end

% Copyright (c) 2016, Igor
% All rights reserved.
%
% Redistribution and use in source and binary forms, with or without
% modification, are permitted provided that the following conditions are
% met:
%
%     * Redistributions of source code must retain the above copyright
%       notice, this list of conditions and the following disclaimer.
%     * Redistributions in binary form must reproduce the above copyright
%       notice, this list of conditions and the following disclaimer in
%       the documentation and/or other materials provided with the distribution
%
% THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
% AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
% IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
% ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE
% LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
% CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
% SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
% INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
% CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
% ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
% POSSIBILITY OF SUCH DAMAGE.

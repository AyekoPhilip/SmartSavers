namespace Smartsaver.Smartsaver;

report 50021 "Channel Trans. Post Mgt."
{
    ApplicationArea = All;
    Caption = 'Channel Trans. Post Mgt.';
    ProcessingOnly=true;
    UseRequestPage=true;
    UsageCategory = Administration;
    dataset
    {
        dataitem(ATMTransaction; "ATM Transaction")
        {

            column(TraceID; "Trace ID")
            {
            }
            trigger OnAfterGetRecord()
            begin
                if not "Posted" then begin
                    if  not tellmgt.TestNoEntriesExist( "Trace ID",Description,1) then begin

                          Posted := true;
                                
                                "Posting Date" := Today;
                                "Posted By" := UserId;
                               if  Modify(true) then begin
                               end;
                            
                                altmgt.Reset();
                                altmgt.SetRange("Trace ID", "Trace ID");
                                if altmgt.FindFirst() then begin
                                    altmgt.Posted := true;
                                    
                                    altmgt."Posting Date" := Today;
                                    altmgt."Posted By" := UserId;
                                    altmgt.Modify(true);
                                end;

                    end;

                end else begin
                    CurrReport.Skip();
                end

            end;
        }
    }
    requestpage
    {
        layout
        {
            area(Content)
            {
                group(GroupName)
                {
                }
            }
        }
        actions
        {
            area(Processing)
            {
            }
        }
    }
    var
        tellmgt: Codeunit "Teller-Post (Yes/No)";
        altmgt: Record "Alt. Channel Entry";
}
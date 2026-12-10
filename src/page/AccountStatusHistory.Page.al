page 50876 "Account Status History"
{
    Caption = 'Account Status History';
    PageType = List;
    SourceTable = "Account Status Change Entry";
    SourceTableView = sorting("Account No.", "Changed At") order(descending);
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    UsageCategory = History;
    ApplicationArea = All;

    layout
    {
        area(content)
        {
            repeater(Entries)
            {
                field("Changed At"; Rec."Changed At")
                {
                    ApplicationArea = All;
                }
                field("Account Type"; Rec."Account Type")
                {
                    ToolTip = 'Specifies whether the account is a savings account or a credit account.';
                    ApplicationArea = All;
                }
                field("Account No."; Rec."Account No.")
                {
                    ApplicationArea = All;
                }
                field("Account Name"; Rec."Account Name")
                {
                    ApplicationArea = All;
                }
                field("Member No."; Rec."Member No.")
                {
                    ApplicationArea = All;
                }
                field("Old Status"; Rec."Old Status")
                {
                    ApplicationArea = All;
                }
                field("New Status"; Rec."New Status")
                {
                    ApplicationArea = All;
                }
                field("Old Blocked"; Rec."Old Blocked")
                {
                    ToolTip = 'Specifies how the account was blocked before the change.';
                    ApplicationArea = All;
                }
                field("New Blocked"; Rec."New Blocked")
                {
                    ToolTip = 'Specifies how the account is blocked after the change.';
                    ApplicationArea = All;
                }
                field(Reason; Rec.Reason)
                {
                    ApplicationArea = All;
                }
                field("Changed By"; Rec."Changed By")
                {
                    ApplicationArea = All;
                }
            }
        }
    }
}

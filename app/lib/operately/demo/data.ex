defmodule Operately.Demo.Data do
  @moduledoc """
  Data for creating a demo company.

  # Key Field

  Each entity has a 'key' field that is used to identify the entity while creating the demo company.
  You can use the key to reference the entity in other parts of the demo data. For example, you can
  reference a person by their key when adding contributions to the project:

  ```
  people: [
    %{
      key: :ceo      <--- Defined here
      name: "Alice Johnson",
      title: "Chief Executive Officer (CEO)",
      avatar: "photo-1550525811-e5869dd03032",
    }
  ],

  projects: %{
    key: :project_alpha,
    name: "Project Alpha",
    champion: :ceo   <--- Referenced here
  }
  ```

  Each key must be unique within the data set.

  The demo builder will inject the following keys:
    - :company
    - :company_space
    - :owner

  # Invitations and Outside Collaborators

  Set `invited: true` on a person to keep their invitation open.
  Add outside collaborators under `outside_collaborators` and reference them
  in spaces or projects like any other person key.

  Add `contact_methods` to a person to populate their company-visible contact details.
  Use fictional phone numbers and example domains.

  # Avatars

  The avatars are sourced from Unsplash. To add an avatar, go to unsplash.com,
  filter for faces, set that you want to see only free photos, and copy the
  photo ID from the URL.

  """
  def data do
    %{
      owner_description: "I set company priorities and work with team leads on quarterly planning. I review the operating playbook, expansion plans, and financial milestones so teams can make decisions that support the same goals.",
      people: [
        %{
          key: :bob_williams,
          name: "Bob Williams",
          title: "Chief Operating Officer (COO)",
          description: "I lead company operations. I run quarterly planning with team leads and document core processes in the company playbook so we can grow without rebuilding how we work each quarter.",
          contact_methods: [
            %{type: :phone, label: "Work phone", value: "+1 415 555 0101"},
            %{type: :phone, label: "Backup phone", value: "+1 415 555 0102"},
            %{type: :slack, value: "https://slack.example/team/UDEMOCOO"},
            %{type: :whatsapp, value: "+1 415 555 0101"}
          ],
          avatar: "photo-1500648767791-00dcc994a43e",
          reports_to: :owner
        },
        %{
          key: :martin_smith,
          name: "Martin Smith",
          title: "Chief Financial Officer (CFO)",
          description: "I lead finance, including cash planning, quarterly close, and investor reporting. I maintain our runway model and prepare the financial projections for Series A.",
          contact_methods: [
            %{type: :phone, label: "Work phone", value: "+1 415 555 0105"},
            %{type: :email, label: "Work email", value: "martin.smith@acme.example"}
          ],
          avatar: "photo-1472099645785-5658abf4ff4e",
          reports_to: :owner
        },
        %{
          key: :david_brown,
          name: "David Brown",
          title: "Chief Technology Officer (CTO)",
          description: "I set engineering priorities and own technical architecture, reliability, and release readiness. I work with Product and Design to agree on what we can ship and keep customer-facing changes safe to roll out.",
          contact_methods: [
            %{type: :phone, label: "Work phone", value: "+1 415 555 0103"},
            %{type: :phone, label: "Backup phone", value: "+1 415 555 0104"},
            %{type: :slack, value: "https://slack.example/team/UDEMOCTO"},
            %{type: :signal, value: "+1 415 555 0103"}
          ],
          avatar: "photo-1491528323818-fdd1faba62cc",
          reports_to: :owner
        },
        %{
          key: :emily_davis,
          name: "Emily Davis",
          title: "Chief Marketing Officer (CMO)",
          description: "I lead marketing and own our user growth goals. I set campaign priorities and work with Sales and Product to turn research into clearer positioning and more effective launches.",
          contact_methods: [
            %{type: :phone, label: "Work phone", value: "+1 415 555 0106"},
            %{type: :slack, value: "https://slack.example/team/UDEMOCMO"}
          ],
          avatar: "photo-1438761681033-6461ffad8d80",
          reports_to: :owner
        },
        %{
          key: :frank_miller,
          name: "Frank Miller",
          title: "VP of Product",
          description: "I lead product planning and decide which customer problems go on the roadmap. I work with Design and Engineering to improve activation and retention and to set clear launch criteria for new features.",
          contact_methods: [
            %{type: :email, label: "Work email", value: "frank.miller@acme.example"},
            %{type: :slack, value: "https://slack.example/team/UDEMOPRODUCT"}
          ],
          avatar: "photo-1633332755192-727a05c4013d",
          reports_to: :david_brown
        },
        %{
          key: :grace_wilson,
          name: "Grace Wilson",
          title: "VP of Compliance",
          description: "I lead compliance and help teams translate policy requirements into practical controls. I review process changes, coordinate audit evidence, and work with Operations to keep our documentation current.",
          avatar: "photo-1494790108377-be9c29b29330",
          invited: true,
          reports_to: :bob_williams
        },
        %{
          key: :jack_thomas,
          name: "Jack Thomas",
          title: "VP of Customer Success",
          description: "I lead Customer Success and work with customers from onboarding through renewal. I share recurring issues with Product and help define how we hire and train the support team.",
          avatar: "photo-1579038773867-044c48829161",
          reports_to: :bob_williams
        },
        %{
          key: :karen_martinez,
          name: "Karen Martinez",
          title: "VP of Human Resources",
          description: "I lead hiring and onboarding. I coordinate the UX designer and customer support searches and work with managers to make sure each new hire has a clear first week and a plan for their first 90 days.",
          avatar: "photo-1534528741775-53994a69daeb",
          reports_to: :bob_williams
        },
        %{
          key: :liam_harris,
          name: "Liam Harris",
          title: "VP of Design",
          description: "I lead product design and maintain the design system. I work with Product and Engineering on collaboration workflows, review prototypes, and help set the bar for design quality before releases.",
          avatar: "photo-1489980557514-251d61e3eeb6",
          reports_to: :david_brown
        },
        %{
          key: :noah_lewis,
          name: "Noah Lewis",
          title: "Director of Sales",
          description: "I lead the sales team and track how qualified leads turn into customers. I work with Marketing on ad targeting and use pipeline feedback to improve qualification and sales follow-up.",
          avatar: "photo-1568602471122-7832951cc4c5",
          reports_to: :emily_davis
        },
        %{
          key: :olivia_hall,
          name: "Olivia Hall",
          title: "Product Manager",
          description: "I lead the customer referral program. I turn customer research into product experiments and work with Design and Engineering on the in-app referral flow, rewards, and how we’ll measure adoption.",
          avatar: "photo-1531123897727-8f129e1688ce",
          reports_to: :frank_miller
        },
        %{
          key: :paul_young,
          name: "Paul Young",
          title: "Director of Business Development",
          description: "I evaluate new markets and partnerships. I coordinate customer interviews and market research, then use the findings to assess opportunities such as expansion into Germany and the enterprise sales workflow.",
          avatar: "photo-1600180758890-6b94519a8ba6",
          reports_to: :emily_davis
        },
        %{
          key: :quinn_walker,
          name: "Quinn Walker",
          title: "Director of Operations",
          description: "I turn recurring internal work into repeatable processes. I build templates for common workflows, document handoffs between teams, and help teams adopt the company playbook.",
          avatar: "photo-1584999734482-0361aecad844",
          reports_to: :bob_williams
        },
        %{
          key: :rachel_king,
          name: "Rachel King",
          title: "Director of Marketing",
          description: "I run acquisition campaigns and own the onboarding localization work for new markets. I coordinate copy, landing pages, and conversion tracking so we can see which changes bring in and activate more users.",
          avatar: "photo-1502031882019-24c0bccfffc6",
          reports_to: :emily_davis
        },
        %{
          key: :walter_baker,
          name: "Walter Baker",
          title: "Lead Software Engineer",
          description: "I lead engineering delivery for new collaboration features. I build and review changes across the stack, support beta customers, and use their feedback to prioritize fixes before a wider release.",
          avatar: "photo-1521341957697-b93449760f30",
          invited: true,
          reports_to: :david_brown
        },
      ],
      outside_collaborators: [
        %{
          key: :diego_ramirez,
          name: "Diego Ramirez",
          title: "Freelance Product Designer",
          description: "I work with the product team on research, wireframes, and prototypes for collaboration features. I test the proposed flows with users and document design decisions for engineering.",
          avatar: "photo-1506794778202-cad84cf45f1d"
        },
      ],
      spaces: [
        %{
          key: :product_space,
          name: "Product",
          description: "Build and ship high quality features to our customers",
          members: [
            :walter_baker,
            :liam_harris,
            :frank_miller,
          ],
          kpis: [
            %{
              name: "Weekly active workspaces",
              description: "Workspaces where at least one member used the product during the week.",
              champion: :frank_miller,
              unit: "workspaces",
              cadence: :weekly,
              values: [198, 207, 203, 218, 225, 237]
            },
            %{
              name: "Onboarding completion rate",
              description: "Share of new workspaces that complete the setup checklist in their first week.",
              champion: :liam_harris,
              unit: "%",
              cadence: :weekly,
              values: [49, 51, 50, 54, 57, 59]
            },
            %{
              name: "Monthly customer churn",
              description: "Share of paying workspaces at the start of the month that canceled during the month.",
              champion: :frank_miller,
              unit: "%",
              cadence: :monthly,
              values: [5.0, 4.7, 4.3, 4.5, 4.0, 3.8]
            }
          ],
          tasks: [
            %{
              name: "Review beta feedback themes",
              description: "Summarize the top issues from the real-time collaboration beta and propose next steps.",
              assignee: :walter_baker,
              status: :in_progress,
              due_in_days: 5,
              priority: "high",
              size: "medium",
              comments: [
                %{
                  author: :liam_harris,
                  content: "I've started tagging the feedback. Most of it is about the new notifications UI."
                },
                %{
                  author: :walter_baker,
                  content: "Great, let's sync on this tomorrow."
                }
              ]
            },
            %{
              name: "Finalize collaboration UI specs",
              description: "Lock the UI specs for presence indicators and inline comments.",
              assignee: :liam_harris,
              status: :pending,
              due_in_days: 12,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :frank_miller,
                  content: "Make sure to include the new accessibility requirements we discussed."
                },
                %{
                  author: :liam_harris,
                  content: "Will do. I'm adding a section for that now."
                }
              ]
            },
            %{
              name: "Draft Q2 roadmap narrative",
              description: "Prepare the storyline for the Q2 roadmap review with leadership.",
              assignee: :owner,
              status: :in_progress,
              due_in_days: -3,
              priority: "medium",
              size: "medium",
              comments: [
                %{
                  author: :martin_smith,
                  content: "Do we have the final budget numbers for Q2 yet? I need them for the narrative."
                },
                %{
                  author: :owner,
                  content: "Not yet, Martin is finalizing them this week. Use the current forecast range for now."
                }
              ]
            },
            %{
              name: "Instrument collaboration usage metrics",
              description: "Add tracking for adoption, engagement, and session duration across collaboration features.",
              assignee: :walter_baker,
              status: :in_progress,
              due_in_days: 6,
              priority: "high",
              size: "medium",
              comments: [
                %{
                  author: :david_brown,
                  content: "Are we tracking session duration per user?"
                },
                %{
                  author: :walter_baker,
                  content: "Yes, and also the number of concurrent editors."
                }
              ]
            },
            %{
              name: "QA pass for real-time sync edge cases",
              description: "Test offline recovery, simultaneous edits, and conflict resolution scenarios.",
              assignee: :walter_baker,
              status: :pending,
              due_in_days: 10,
              priority: "high",
              size: "large",
              comments: []
            },
            %{
              name: "Plan beta onboarding email flow",
              description: "Draft the onboarding sequence for beta invitees and coordinate with support.",
              assignee: :frank_miller,
              status: :pending,
              due_in_days: 8,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :rachel_king,
                  content: "I have some templates from the last launch we can reuse."
                }
              ]
            },
            %{
              name: "Review accessibility pass for new components",
              description: "Validate keyboard navigation, contrast ratios, and ARIA labels for collaboration UI.",
              assignee: :liam_harris,
              status: :pending,
              due_in_days: 14,
              priority: "low",
              size: "small",
              comments: [
                %{
                  author: :grace_wilson,
                  content: "Please ensure we meet WCAG 2.1 AA standards."
                }
              ]
            },
            %{
              name: "Scope permissions control phase 2",
              description: "Define requirements and acceptance criteria for advanced sharing controls.",
              assignee: :frank_miller,
              status: :canceled,
              due_in_days: -2,
              priority: "medium",
              size: "medium",
              comments: [
                %{
                  author: :frank_miller,
                  content: "Canceling this for now as we decided to push it to Q3."
                }
              ]
            },
            %{
              name: "Close out collaboration launch release notes",
              description: "Finalize release notes and coordinate launch messaging with marketing.",
              assignee: :frank_miller,
              status: :done,
              due_in_days: -1,
              priority: "low",
              size: "small",
              comments: [
                %{
                  author: :emily_davis,
                  content: "Looks good! Ready for publication."
                }
              ]
            }
          ]
        },
        %{
          key: :people_space,
          name: "People",
          description: "Hiring, internal operations, and employee experience",
          members: [
            :karen_martinez,
          ],
          tasks: [
            %{
              name: "Update onboarding checklist for new hires",
              description: "Revise the checklist to include security training and product walkthroughs.",
              assignee: :karen_martinez,
              status: :in_progress,
              due_in_days: 6,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :owner,
                  content: "Don't forget to add the new security training module."
                },
                %{
                  author: :karen_martinez,
                  content: "Added. I also updated the links to the handbook."
                }
              ]
            },
            %{
              name: "Schedule quarterly skill-sharing sessions",
              description: "Plan monthly sessions and confirm speakers across departments.",
              assignee: :karen_martinez,
              status: :pending,
              due_in_days: 12,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :walter_baker,
                  content: "I'd love to do a session on Elixir macro debugging."
                },
                %{
                  author: :karen_martinez,
                  content: "That sounds great, Walter! I'll put you down for February."
                }
              ]
            },
            %{
              name: "Prepare performance review guidelines",
              description: "Draft expectations and calibration steps for managers.",
              assignee: :owner,
              status: :in_progress,
              due_in_days: 18,
              priority: "high",
              size: "medium",
              comments: []
            },
            %{
              name: "Coordinate benefits renewal with broker",
              description: "Review plan options and gather feedback from leadership.",
              assignee: :karen_martinez,
              status: :pending,
              due_in_days: 14,
              priority: "high",
              size: "medium",
              comments: [
                %{
                  author: :martin_smith,
                  content: "Let's try to keep the premium increase under 5% this year."
                }
              ]
            },
            %{
              name: "Collect feedback on remote work policy",
              description: "Survey team members and summarize improvement suggestions.",
              assignee: :karen_martinez,
              status: :done,
              due_in_days: -5,
              priority: "low",
              size: "small",
              comments: [
                %{
                  author: :karen_martinez,
                  content: "Survey results are in. Overall sentiment is very positive."
                }
              ]
            },
            %{
              name: "Launch mentorship program pilot",
              description: "Match mentors and mentees and schedule kickoff sessions.",
              assignee: :karen_martinez,
              status: :pending,
              due_in_days: 22,
              priority: "medium",
              size: "large",
              comments: [
                %{
                  author: :frank_miller,
                  content: "Can I sign up as a mentor?"
                },
                %{
                  author: :karen_martinez,
                  content: "Absolutely! We need more senior leaders involved."
                }
              ]
            }
          ],
          privacy: :invite_only
        },
        %{
          key: :marketing_space,
          name: "Marketing",
          description: "Create product awareness and bring leads",
          members: [
            :rachel_king,
            :olivia_hall,
            :emily_davis,
            :noah_lewis,
            :paul_young
          ],
          kpis: [
            %{
              name: "Marketing-qualified leads",
              description: "New leads from marketing campaigns that meet the criteria for sales follow-up.",
              champion: :emily_davis,
              unit: "leads",
              cadence: :weekly,
              values: [27, 32, 29, 36, 38, 42]
            },
            %{
              name: "Trial signups",
              description: "New workspaces that started a self-serve trial during the week.",
              champion: :rachel_king,
              unit: "signups",
              cadence: :weekly,
              values: [61, 68, 64, 74, 81, 86]
            },
            %{
              name: "Trial-to-paid conversion",
              description: "Share of completed trials that converted to a paid plan.",
              champion: :rachel_king,
              unit: "%",
              cadence: :weekly,
              values: [8.0, 8.6, 9.4, 9.0, 10.2, 11.0]
            }
          ],
          tasks: [
            %{
              name: "Analyze referral program signups",
              description: "Compare referral signups vs paid channels and summarize insights.",
              assignee: :noah_lewis,
              status: :in_progress,
              due_in_days: 4,
              priority: "high",
              size: "medium",
              comments: [
                %{
                  author: :rachel_king,
                  content: "How are the numbers looking compared to last month?"
                },
                %{
                  author: :noah_lewis,
                  content: "Up by 15%. The new incentives are working."
                }
              ]
            },
            %{
              name: "Design swag for annual conference",
              description: "Create designs for t-shirts, stickers, and booths.",
              assignee: :olivia_hall,
              status: :pending,
              due_in_days: 14,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :emily_davis,
                  content: "Let's stick to the new color palette."
                }
              ]
            },
            %{
              name: "Publish Enterprise research summary",
              description: "Compile the Enterprise research findings into a shareable summary deck.",
              assignee: :paul_young,
              status: :pending,
              due_in_days: 9,
              priority: "medium",
              size: "large",
              comments: []
            },
            %{
              name: "Finalize quarterly campaign calendar",
              description: "Confirm key launch dates, channels, and owners for this quarter's campaigns.",
              assignee: :rachel_king,
              status: :done,
              due_in_days: -2,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :noah_lewis,
                  content: "Are we aligning this with the product launch dates?"
                },
                %{
                  author: :rachel_king,
                  content: "Yes, blocked out the weeks of the launch for dedicated promotion."
                }
              ]
            },
            %{
              name: "Draft international market launch messaging",
              description: "Write messaging for landing pages, ads, and onboarding for international markets.",
              assignee: :rachel_king,
              status: :in_progress,
              due_in_days: 7,
              priority: "high",
              size: "medium",
              comments: [
                %{
                  author: :paul_young,
                  content: "Make sure to emphasize our local support availability."
                }
              ]
            },
            %{
              name: "Set up UTM tracking for Enterprise campaign",
              description: "Standardize campaign tags and validate tracking dashboards.",
              assignee: :paul_young,
              status: :in_progress,
              due_in_days: 3,
              priority: "high",
              size: "small",
              comments: [
                %{
                  author: :noah_lewis,
                  content: "Double-check the source parameters for LinkedIn ads."
                }
              ]
            },
            %{
              name: "Publish customer story for collaboration beta",
              description: "Interview a beta customer and publish a short case study.",
              assignee: :emily_davis,
              status: :done,
              due_in_days: -4,
              priority: "medium",
              size: "medium",
              comments: [
                %{
                  author: :olivia_hall,
                  content: "The photos from the on-site visit turned out great."
                }
              ]
            },
            %{
              name: "Refresh paid social creative briefs",
              description: "Update creative briefs for the next sprint of ad testing.",
              assignee: :noah_lewis,
              status: :pending,
              due_in_days: 6,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :olivia_hall,
                  content: "I need these by Friday to start design work."
                }
              ]
            },
            %{
              name: "Compile competitive ad spend estimates",
              description: "Estimate ad budgets for key competitors across channels.",
              assignee: :rachel_king,
              status: :canceled,
              due_in_days: -1,
              priority: "low",
              size: "small",
              comments: [
                %{
                  author: :martin_smith,
                  content: "This data will be useful for the board deck."
                }
              ]
            },
            %{
              name: "Create referral program FAQ page",
              description: "Write answers for reward eligibility, timing, and tiers.",
              assignee: :olivia_hall,
              status: :done,
              due_in_days: -2,
              priority: "low",
              size: "small",
              comments: [
                %{
                  author: :jack_thomas,
                  content: "Can we add a section about reward expiration?"
                }
              ]
            },
            %{
              name: "Plan webinar calendar for Q2",
              description: "Select themes, speakers, and dates for the next webinar series.",
              assignee: :owner,
              status: :in_progress,
              due_in_days: 20,
              priority: "medium",
              size: "large",
              comments: []
            },
            %{
              name: "Book influencer partnerships for referral launch",
              description: "Identify partners and draft outreach for referral promotion.",
              assignee: :olivia_hall,
              status: :pending,
              due_in_days: 15,
              priority: "medium",
              size: "medium",
              comments: [
                %{
                  author: :rachel_king,
                  content: "Focus on influencers in the B2B SaaS space."
                }
              ]
            }
          ]
        },
        %{
          key: :finance_space,
          name: "Finance",
          description: "Providing accurate and timely financial info and safeguarding company assets",
          members: [
            :martin_smith,
          ],
          kpis: [
            %{
              name: "Monthly recurring revenue",
              description: "Monthly revenue from active subscriptions, excluding one-time charges.",
              champion: :martin_smith,
              unit: "USD",
              cadence: :monthly,
              values: [100_000, 104_000, 108_500, 107_800, 115_000, 120_000]
            },
            %{
              name: "Net cash burn",
              description: "Operating cash paid out minus operating cash received during the month.",
              champion: :martin_smith,
              unit: "USD",
              cadence: :monthly,
              values: [104_000, 99_000, 102_000, 93_000, 91_000, 85_000]
            },
            %{
              name: "Cash runway",
              description: "Months of operations the company can fund at its current burn rate.",
              champion: :martin_smith,
              unit: "months",
              cadence: :monthly,
              values: [3.5, 3.8, 3.6, 4.2, 4.6, 5.0]
            }
          ],
          tasks: [
            %{
              name: "Close December month-end books",
              description: "Finalize reconciliations and post adjusting journal entries.",
              assignee: :martin_smith,
              status: :done,
              due_in_days: -3,
              priority: "high",
              size: "medium",
              comments: [
                %{
                  author: :owner,
                  content: "Let me know when the preliminary numbers are ready."
                },
                %{
                  author: :martin_smith,
                  content: "Should be done by EOD tomorrow."
                }
              ]
            },
            %{
              name: "Update cash runway model",
              description: "Refresh projections with latest burn and hiring plans.",
              assignee: :martin_smith,
              status: :in_progress,
              due_in_days: 5,
              priority: "high",
              size: "medium",
              comments: [
                %{
                  author: :david_brown,
                  content: "Does this include the new hires for engineering?"
                },
                %{
                  author: :martin_smith,
                  content: "Yes, factored in 3 new devs starting in Q2."
                }
              ]
            },
            %{
              name: "Review vendor contract renewals",
              description: "Audit renewal dates and flag contracts for renegotiation.",
              assignee: :martin_smith,
              status: :canceled,
              due_in_days: -4,
              priority: "medium",
              size: "small",
              comments: [
                %{
                  author: :grace_wilson,
                  content: "Please check the termination clauses on the software contracts."
                }
              ]
            },
            %{
              name: "Prepare board finance update",
              description: "Draft slides covering cash, ARR, and KPIs for the board pack.",
              assignee: :owner,
              status: :in_progress,
              due_in_days: 12,
              priority: "high",
              size: "medium",
              comments: []
            },
            %{
              name: "Reconcile ARR and churn report",
              description: "Align billing data with revenue recognition for the month.",
              assignee: :martin_smith,
              status: :pending,
              due_in_days: 7,
              priority: "high",
              size: "small",
              comments: [
                %{
                  author: :martin_smith,
                  content: "Found a discrepancy in the Enterprise tier churn calculations. Investigating."
                }
              ]
            },
            %{
              name: "Collect department budget inputs",
              description: "Gather headcount and spend requests for Q2 planning.",
              assignee: :martin_smith,
              status: :pending,
              due_in_days: 15,
              priority: "medium",
              size: "large",
              comments: [
                %{
                  author: :frank_miller,
                  content: "Product team budget submitted."
                },
                %{
                  author: :emily_davis,
                  content: "Marketing budget coming in shortly."
                }
              ]
            }
          ]
        }
      ],
      goals: [
        %{
          key: :accelerate_user_growth,
          name: "Grow self-serve revenue",
          discussions: [
            %{
              title: "Which referral channel should we expand?",
              content: "Partner referrals brought in fewer trials than paid search, but more of those teams became customers. Can we break out revenue by channel before we move the budget?"
            },
            %{
              title: "When should sales join a trial?",
              content: "Two trial teams asked about annual billing before they had finished onboarding. Could we offer a call when a team first asks about procurement?"
            }
          ],
          description: "Grow self-serve revenue by improving trial quality, referral loops, and the handoff from high-intent leads to sales.",
          space: :marketing_space,
          champion: :emily_davis,
          reviewer: :frank_miller,
          timeframe: :current_year,
          targets: [
            %{name: "Add new paying customers", from: 0, to: 60, unit: "customers"},
            %{name: "Grow qualified pipeline", from: 250, to: 500, unit: "leads"}
          ],
          update: %{
            content: "Self-serve revenue is moving in the right direction. Paid acquisition and referrals are both contributing, and the enterprise pipeline is starting to convert into qualified opportunities.",
            target_values: [34, 390]
          }
        },
        %{
          key: :increase_user_acquisition,
          name: "Convert more visitors into customers",
          discussions: [
            %{
              title: "Where do trial teams get stuck?",
              content: "The trial recordings show people inviting teammates and then leaving an empty workspace. What would we learn by giving half of new teams a sample project?"
            }
          ],
          description: "Increase the share of qualified visitors who start a trial, understand the product quickly, and become paying customers.",
          space: :marketing_space,
          champion: :rachel_king,
          reviewer: :emily_davis,
          parent: :accelerate_user_growth,
          targets: [
            %{name: "Add new customers", from: 0, to: 20, unit: "customers"},
            %{name: "Lift trial-to-paid conversion", from: 8, to: 14, unit: "%"}
          ],
          update: %{
            content: "The acquisition goal is on track: 12 of 20 new customers are in, and the trial conversion rate has moved from 8% to 11% after the latest onboarding and ad tests.",
            target_values: [12, 11]
          }
        },
        %{
          key: :expand_into_new_markets,
          name: "Open two repeatable market segments",
          discussions: [
            %{
              title: "What still needs localizing for the EU pilot?",
              content: "The pilot customers could finish setup in English, but their finance teams asked for local invoice examples. What else do they need before they can approve a purchase?"
            }
          ],
          description: "Validate two segments where positioning, sales motion, and onboarding can be repeated without custom work for every account.",
          space: :marketing_space,
          champion: :paul_young,
          reviewer: :emily_davis,
          parent: :accelerate_user_growth,
          targets: [
            %{name: "Validate enterprise pipeline", from: 0, to: 30, unit: "qualified accounts"},
            %{name: "Launch first international segment", from: 0, to: 2, unit: "markets"}
          ],
          update: %{
            status: :caution,
            content: "Enterprise research is producing qualified accounts, and the international launch is narrowed to one region. We still need sharper localization before scaling the second segment.",
            target_values: [12, 1]
          }
        },
        %{
          key: :improve_product,
          name: "Improve activation and retention",
          discussions: [
            %{
              title: "Which workflow should we time next?",
              content: "Opening a project is faster now. Could we time someone assigning the first task as well? That is where the last two usability sessions slowed down."
            },
            %{
              title: "How should we follow up with quiet teams?",
              content: "Some teams completed onboarding and then stopped updating their projects. What should we ask them before we try another reminder email?"
            }
          ],
          description: "Make the product easier to adopt and harder to leave by improving core workflows, collaboration, and early customer outcomes.",
          space: :product_space,
          champion: :frank_miller,
          reviewer: :owner,
          targets: [
            %{name: "Reduce monthly churn rate", from: 5, to: 2, unit: "%"},
            %{name: "Reduce average time to complete core task", from: 45, to: 30, unit: "seconds"}
          ],
          update: %{
            content: "We're making steady progress on reducing our churn rate and improving user efficiency. The new collaborative features are receiving positive feedback in beta testing.",
            target_values: [3.8, 38]
          }
        },
        %{
          key: :enhance_product_functionality,
          name: "Ship collaboration workflows customers adopt",
          discussions: [
            %{
              title: "What counts as repeat use in the beta?",
              content: "A dozen teams tried the shared editor during onboarding. I would like to count how many come back to edit a second document together. Does that capture adoption?"
            }
          ],
          description: "Deliver collaboration improvements that customers use in real work, with clear adoption signals from beta through rollout.",
          space: :product_space,
          champion: :liam_harris,
          reviewer: :frank_miller,
          parent: :improve_product,
          targets: [
            %{name: "Deliver top requested product enhancements", from: 0, to: 5, unit: "deliverables"}
          ],
          update: %{
            content: "We've successfully launched two major enhancements this quarter. The team is making good progress on the remaining features.",
            target_values: [2]
          }
        },
        %{
          key: :scale_up_company,
          name: "Make company operations repeatable",
          discussions: [
            %{
              title: "Which hiring decisions need a finance review?",
              content: "Two teams are ready to open roles. Can we agree on a spend threshold so managers know when they can post a role and when to bring it to Finance?"
            }
          ],
          description: "Turn the company operating rhythm into repeatable workflows for hiring, planning, finance, and cross-functional execution.",
          space: :company_space,
          champion: :bob_williams,
          reviewer: :owner,
          timeframe: :current_year,
          targets: [
            %{name: "Fill approved roles", from: 15, to: 25, unit: "employees"},
            %{name: "Reach ARR target", from: 1.2, to: 2, unit: "M$"}
          ],
          update: %{
            status: :caution,
            content: "We're making good progress on documenting processes and expanding the team. However, we're slightly behind on our financial goals and may need to adjust our strategy.",
            target_values: [18, 1.44]
          }
        },
        %{
          key: :document_core_business_processes,
          name: "Standardize the company playbook",
          discussions: [
            %{
              title: "Can a new manager follow the escalation guide?",
              content: "Could someone who missed the incident review walk through the new guide? I want to know where they would look for the on-call owner."
            }
          ],
          description: "Document the workflows managers rely on most so onboarding, escalations, and planning happen consistently across teams.",
          space: :company_space,
          champion: :bob_williams,
          reviewer: :owner,
          parent: :scale_up_company,
          targets: [
            %{name: "Document priority workflows", from: 40, to: 80, unit: "%"}
          ],
          update: %{
            content: "We've made significant progress in documenting our core processes. The team has completed 60% of the documentation, and we're on track to meet our goal.",
            target_values: [60]
          }
        },
        %{
          key: :expand_team_capabilities,
          name: "Build the next hiring bench",
          discussions: [
            %{
              title: "Who can mentor the next cohort?",
              content: "Three hires are through onboarding. Which parts of their first month needed a buddy, and who has time to cover those sessions for the next two hires?"
            }
          ],
          description: "Fill the next wave of approved roles while helping current team members grow into the responsibilities the company needs.",
          space: :people_space,
          champion: :karen_martinez,
          reviewer: :bob_williams,
          parent: :scale_up_company,
          targets: [
            %{name: "Onboard approved roles", from: 1, to: 5, unit: "roles"},
            %{name: "Team members complete individual development plans", from: 60, to: 90, unit: "%"}
          ],
          update: %{
            content: "We've successfully hired 3 out of the 5 key roles. The individual development plan initiative is progressing well, with 75% of team members having completed their plans.",
            target_values: [3, 75]
          }
        },
        %{
          key: :ensure_financial_stability,
          name: "Extend runway for Series A",
          discussions: [
            %{
              title: "Which renewals belong in the runway forecast?",
              content: "Two expansion deals are still in procurement. Can we model runway with signed renewals alone before we decide which expenses to defer?"
            },
            %{
              title: "Can we move the annual tooling payment?",
              content: "Our largest software renewal lands just before several customer invoices are due. Has anyone asked the vendor what quarterly billing would cost?"
            }
          ],
          description: "Create enough runway and revenue momentum to enter the Series A process with credible options and fewer financing risks.",
          space: :finance_space,
          champion: :martin_smith,
          reviewer: :owner,
          parent: :scale_up_company,
          targets: [
            %{name: "Reach 18 months runway", from: 3, to: 18, unit: "months"},
            %{name: "Increase monthly recurring revenue (MRR)", from: 100, to: 150, unit: "K$"}
          ],
          update: %{
            status: :off_track,
            content: "Runway is only at 5 months and MRR is at $120K, so we need to tighten spend and accelerate expansion revenue before the Series A process starts.",
            target_values: [5, 120]
          }
        }
      ],
      projects: [
        %{
          key: :refine_ad_targeting,
          name: "Improve paid acquisition conversion",
          space: :marketing_space,
          champion: :noah_lewis,
          reviewer: :emily_davis,
          contributors: [
            %{person: :noah_lewis, responsibility: "Growth Marketer"},
            %{person: :rachel_king, responsibility: "Director of Marketing"}
          ],
          start_offset_days: -18,
          due_in_days: 31,
          goal: :increase_user_acquisition,
          description: "This project improves the paid acquisition path from first ad click to paid account. The team is tightening targeting, testing clearer creative, and using conversion data to move budget toward the audiences most likely to become customers.",
          check_ins: [
            %{
              status: :caution,
              content: "Initial campaigns are live, but conversion quality is uneven. We're narrowing the audience and separating founder-led teams from broader productivity traffic.",
              days_ago: 14
            },
            %{
              status: :on_track,
              content: "The performance dashboard is in place and early tests show better lead quality from operations and product leadership audiences. Next step is choosing the winning creative set.",
              days_ago: 7
            },
            %{
              status: :on_track,
              content: "Ad-to-signup conversion moved from 2.8% to 3.5% this week. We're ready to shift budget to the two best-performing audiences and finish the analysis milestone.",
              days_ago: 1
            }
          ],
          milestones: [
            %{
              title: "Ideal customer profile created",
              status: :done,
              tasks: [
                %{
                  name: "Interview 5 high-LTV customers",
                  description: "Run qualitative interviews focused on acquisition channels and ad resonance.",
                  assignee: :noah_lewis,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :noah_lewis,
                      content: "Scheduled 3 interviews so far."
                    }
                  ]
                },
                %{
                  name: "Synthesize ICP attributes",
                  description: "Summarize demographics, pains, and messaging triggers in the ICP doc.",
                  assignee: :emily_davis,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :emily_davis,
                      content: "Look for commonalities in their tech stack."
                    }
                  ]
                },
                %{
                  name: "Publish ICP doc in resource hub",
                  description: "Upload the finalized ICP and share it with the marketing team.",
                  assignee: :rachel_king,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "5 new ad creatives launched",
              status: :done,
              tasks: [
                %{
                  name: "Write creative briefs for key segments",
                  description: "Draft briefs for developer, team lead, and operations personas.",
                  assignee: :rachel_king,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Just static images for now."
                    }
                  ]
                },
                %{
                  name: "Design and export ad creatives",
                  description: "Produce final assets and sizes for each channel.",
                  assignee: :olivia_hall,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :noah_lewis,
                      content: "Please include a variation with the dark theme."
                    }
                  ]
                },
                %{
                  name: "QA campaign setup and tracking",
                  description: "Verify links, UTMs, and creative mapping before launch.",
                  assignee: :emily_davis,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "A/B test results analyzed",
              status: :pending,
              tasks: [
                %{
                  name: "Compile performance dashboard",
                  description: "Pull CTR, conversion, and CAC data across variants.",
                  assignee: :noah_lewis,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :martin_smith,
                      content: "Ensure we're tracking CAC payback period."
                    }
                  ]
                },
                %{
                  name: "Analyze winner and loser creatives",
                  description: "Identify patterns in high-performing visuals and copy.",
                  assignee: :rachel_king,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "The 'Team Collaboration' angle seems to be performing best."
                    }
                  ]
                },
                %{
                  name: "Present findings to growth team",
                  description: "Share insights and propose next steps.",
                  assignee: :noah_lewis,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Next iteration planned",
              status: :pending,
              tasks: [
                %{
                  name: "Brainstorm new creative angles",
                  description: "Ideate new concepts based on test learnings.",
                  assignee: :olivia_hall,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :olivia_hall,
                      content: "Let's try a video ad next."
                    }
                  ]
                },
                %{
                  name: "Update targeting parameters",
                  description: "Refine audience definitions and exclusions.",
                  assignee: :noah_lewis,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: []
                },
                %{
                  name: "Set budget for next sprint",
                  description: "Allocate spend across successful channels.",
                  assignee: :emily_davis,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: [
                    %{
                      author: :emily_davis,
                      content: "Approved for a 20% budget increase."
                    }
                  ]
                }
              ]
            },

            %{
              title: "Developer community campaign tested",
              status: :pending,
              tasks: [
                %{
                  name: "Draft developer community ad variants",
                  description: "Write and score copy variants for developer audiences.",
                  assignee: :noah_lewis,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :noah_lewis,
                      content: "Focusing on teams that need clearer operating rhythm, not generic productivity."
                    },
                    %{
                      author: :paul_young,
                      content: "Make sure the copy connects the operating cadence pain to measurable team outcomes."
                    }
                  ]
                },
                %{
                  name: "Select community sponsorship slots",
                  description: "Choose newsletters and communities where operators and technical founders spend time.",
                  assignee: :paul_young,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :paul_young,
                      content: "Prioritizing founder newsletters and product-led growth communities."
                    }
                  ]
                },
                %{
                  name: "Monitor spend and optimize bids",
                  description: "Adjust bids and placements to hit the click-through goal.",
                  assignee: :emily_davis,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            }
          ]
        },
        %{
          key: :implement_in_app_referral_program,
          name: "Launch customer referral program",
          space: :marketing_space,
          champion: :olivia_hall,
          reviewer: :emily_davis,
          contributors: [
            %{person: :olivia_hall, responsibility: "Product Manager"}
          ],
          start_offset_days: -8,
          due_in_days: 45,
          goal: :increase_user_acquisition,
          description: "This project gives happy customers a simple way to invite peers and tracks the full referral loop from invitation through paid conversion. The team is focusing on a clear invite flow, practical account credits, and support-ready rollout materials.",
          check_ins: [
            %{
              status: :caution,
              content: "The invitation flow is usable, but the reward rules need one more pass with finance and support before we widen the pilot.",
              days_ago: 10
            },
            %{
              status: :caution,
              content: "Reward rules are approved, but the support macros are still behind. We're keeping the pilot small until support has the final guidance.",
              days_ago: 3
            }
          ],
          milestones: [
            %{
              title: "Referral invitation flow implemented",
              status: :done,
              tasks: [
                %{
                  name: "Finalize referral entry flow wireframes",
                  description: "Lock the entry flow wireframes and approve interactions.",
                  assignee: :olivia_hall,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :olivia_hall,
                      content: "Wireframes are attached. Please review the invite modal and confirmation state."
                    },
                    %{
                      author: :emily_davis,
                      content: "Looks good. The copy on the success state is very clear."
                    }
                  ]
                },
                %{
                  name: "Define reward visuals and microcopy",
                  description: "Prepare the reward visuals and in-product microcopy.",
                  assignee: :rachel_king,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Using a simple account credit badge instead of anything too playful."
                    }
                  ]
                },
                %{
                  name: "QA referral CTA placement",
                  description: "Verify CTA placement across onboarding and settings.",
                  assignee: :emily_davis,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Reward ledger and controls implemented",
              status: :pending,
              tasks: [
                %{
                  name: "Validate account credit rules",
                  description: "Confirm credit amounts, eligibility windows, and abuse safeguards with finance.",
                  assignee: :owner,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :owner,
                      content: "Let's keep the first version to account credits and avoid cash payouts."
                    },
                    %{
                      author: :paul_young,
                      content: "Agreed. Simpler for customers and easier for support to explain."
                    },
                    %{
                      author: :owner,
                      content: "Good call. Updating the rollout doc with the final credit rules."
                    }
                  ]
                },
                %{
                  name: "Implement reward ledger",
                  description: "Define data structures for reward credits and redemptions.",
                  assignee: :paul_young,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :paul_young,
                      content: "Draft schema is up for review. It handles partial redemptions."
                    }
                  ]
                },
                %{
                  name: "Security review of payout flow",
                  description: "Review payout workflows and document threat mitigations.",
                  assignee: :emily_davis,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: [
                    %{
                      author: :emily_davis,
                      content: "We need to ensure rate limiting on payout requests."
                    },
                    %{
                      author: :paul_young,
                      content: "Added to the security checklist."
                    }
                  ]
                }
              ]
            },
            %{
              title: "Tiered reward system launched",
              status: :pending,
              tasks: [
                %{
                  name: "Define tier thresholds and perks",
                  description: "Set thresholds, perks, and messaging for each tier.",
                  assignee: :olivia_hall,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :olivia_hall,
                      content: "Thinking Bronze: 1 referral, Silver: 5, Gold: 10."
                    },
                    %{
                      author: :rachel_king,
                      content: "Maybe start Silver at 3 to make it more attainable?"
                    }
                  ]
                },
                %{
                  name: "Update in-app rewards screen",
                  description: "Add tier indicators and progress tracking to the rewards UI.",
                  assignee: :rachel_king,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Will reuse the progress bar component from onboarding."
                    }
                  ]
                },
                %{
                  name: "Draft FAQ and support macros",
                  description: "Prepare customer support responses for tiered rewards.",
                  assignee: :emily_davis,
                  status: :canceled,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Referral program soft-launched to top users",
              status: :pending,
              tasks: [
                %{
                  name: "Select pilot cohort list",
                  description: "Identify and confirm the initial group of pilot users.",
                  assignee: :olivia_hall,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :olivia_hall,
                      content: "Pulling the list of users with NPS > 9."
                    }
                  ]
                },
                %{
                  name: "Schedule launch email sequence",
                  description: "Draft and schedule the launch communications.",
                  assignee: :rachel_king,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Drafting the 'You're Invited' email."
                    },
                    %{
                      author: :olivia_hall,
                      content: "Let's emphasize the exclusivity in the subject line."
                    }
                  ]
                },
                %{
                  name: "Set up feedback survey",
                  description: "Create the survey to capture pilot feedback.",
                  assignee: :paul_young,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            }
          ]
        },
        %{
          key: :conduct_market_research_enterprise,
          name: "Validate enterprise sales motion",
          space: :marketing_space,
          champion: :paul_young,
          reviewer: :emily_davis,
          contributors: [
            %{person: :paul_young, responsibility: "Enterprise GTM Lead"}
          ],
          start_offset_days: -21,
          due_in_days: 58,
          goal: :expand_into_new_markets,
          description: "This project validates whether larger accounts can be sold through a repeatable motion. The team is interviewing qualified accounts, testing conference outreach, and turning sales feedback into packaging and onboarding changes.",
          check_in: %{
            status: :on_track,
            content: "Enterprise interviews are producing a consistent buying pattern. We have 12 qualified accounts and are using the next two weeks to test pricing and onboarding assumptions."
          },
          milestones: [
            %{
              title: "Specialist consultant hired",
              status: :done,
              tasks: [
                %{
                  name: "Create consultant brief and scope",
                  description: "Draft the objectives and deliverables for the consultant.",
                  assignee: :paul_young,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :paul_young,
                      content: "Key requirement: Experience with B2B SaaS in DACH region."
                    },
                    %{
                      author: :emily_davis,
                      content: "Make sure to include a clause about non-compete."
                    }
                  ]
                },
                %{
                  name: "Review proposals and shortlist",
                  description: "Evaluate proposals and select the top candidates.",
                  assignee: :rachel_king,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "We have 3 strong candidates. Scheduling interviews."
                    }
                  ]
                },
                %{
                  name: "Finalize contract and kickoff call",
                  description: "Complete contracting and run the kickoff meeting.",
                  assignee: :emily_davis,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Enterprise founder event meetings booked",
              status: :pending,
              tasks: [
                %{
                  name: "Prepare event meeting goals",
                  description: "Define target outcomes and meeting priorities.",
                  assignee: :paul_young,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :paul_young,
                      content: "Aiming for 20 qualified leads."
                    },
                    %{
                      author: :noah_lewis,
                      content: "Focus on meeting decision makers from FinTech."
                    }
                  ]
                },
                %{
                  name: "Compile list of target companies",
                  description: "Identify prospective partners and customers to meet.",
                  assignee: :noah_lewis,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :noah_lewis,
                      content: "Added 50 companies to the target list."
                    }
                  ]
                },
                %{
                  name: "Book travel and booth materials",
                  description: "Finalize travel plans and prepare conference assets.",
                  assignee: :emily_davis,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Focus groups conducted",
              status: :pending,
              tasks: [
                %{
                  name: "Recruit Enterprise participants",
                  description: "Recruit at least 12 participants for the sessions.",
                  assignee: :paul_young,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :paul_young,
                      content: "Reaching out to our existing waitlist first."
                    },
                    %{
                      author: :rachel_king,
                      content: "Consider offering an Amazon gift card as an incentive."
                    }
                  ]
                },
                %{
                  name: "Draft moderator guide and script",
                  description: "Prepare discussion prompts and session flow.",
                  assignee: :rachel_king,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Focusing on the procurement process pain points."
                    }
                  ]
                },
                %{
                  name: "Synthesize session notes",
                  description: "Compile observations and summarize findings.",
                  assignee: :emily_davis,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Competitor analysis completed",
              status: :pending,
              tasks: [
                %{
                  name: "Build competitor feature matrix",
                  description: "Document feature sets and gaps across competitors.",
                  assignee: :paul_young,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :paul_young,
                      content: "Comparing us against Asana, Jira, and Monday."
                    },
                    %{
                      author: :emily_davis,
                      content: "Don't forget to include ClickUp."
                    }
                  ]
                },
                %{
                  name: "Estimate pricing and packaging ranges",
                  description: "Summarize pricing ranges and plan tiers.",
                  assignee: :emily_davis,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :emily_davis,
                      content: "Looking at per-seat vs flat-rate models."
                    }
                  ]
                },
                %{
                  name: "Summarize differentiation opportunities",
                  description: "Identify positioning and feature opportunities.",
                  assignee: :rachel_king,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            }
          ]
        },
        %{
          key: :develop_international_expansion,
          name: "Localize onboarding for EU launch",
          space: :marketing_space,
          champion: :rachel_king,
          reviewer: :emily_davis,
          contributors: [
            %{person: :rachel_king, responsibility: "Lifecycle Marketing Lead"}
          ],
          start_offset_days: -28,
          due_in_days: 25,
          goal: :expand_into_new_markets,
          description: "This project prepares the first EU onboarding experience by localizing core lifecycle messages, support docs, and customer proof. The team is keeping scope narrow so the launch can move without a full product localization effort.",
          check_in: %{
            status: :caution,
            content: "German and French onboarding copy is drafted, but legal review is slower than expected. We're holding the launch date until the compliance notes are resolved."
          },
          milestones: [
            %{
              title: "EU onboarding requirements confirmed",
              status: :done,
              tasks: [
                %{
                  name: "Interview EU prospects",
                  description: "Run interviews to capture local scheduling needs.",
                  assignee: :rachel_king,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Spoke with prospects in Berlin, Paris, and Dublin. Local proof points matter more than we expected."
                    },
                    %{
                      author: :emily_davis,
                      content: "Did they mention mobile usage patterns?"
                    }
                  ]
                },
                %{
                  name: "Document feature concept brief",
                  description: "Write the concept brief and success criteria.",
                  assignee: :emily_davis,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :emily_davis,
                      content: "Brief is ready. I've included the 'Async First' principle."
                    }
                  ]
                },
                %{
                  name: "Review concept with product",
                  description: "Align the concept with product and design teams.",
                  assignee: :olivia_hall,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Product copy localization completed",
              status: :done,
              tasks: [
                %{
                  name: "Translate core onboarding flows",
                  description: "Localize onboarding content and key product screens.",
                  assignee: :rachel_king,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Starting with French and German."
                    },
                    %{
                      author: :emily_davis,
                      content: "Please check the length constraints for German strings."
                    }
                  ]
                },
                %{
                  name: "Review tone and cultural nuances",
                  description: "Ensure language matches regional norms.",
                  assignee: :emily_davis,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :emily_davis,
                      content: "The tone in Japan should be more formal than in the US."
                    }
                  ]
                },
                %{
                  name: "Proofread final copy set",
                  description: "Proofread the final copy before implementation.",
                  assignee: :olivia_hall,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Global coworking space partnerships established",
              status: :done,
              tasks: [
                %{
                  name: "Identify coworking partners",
                  description: "Create a shortlist of potential partner spaces.",
                  assignee: :paul_young,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :paul_young,
                      content: "Shortlisted WeWork and Impact Hub."
                    },
                    %{
                      author: :rachel_king,
                      content: "Also look at local independent spaces."
                    }
                  ]
                },
                %{
                  name: "Draft partnership outreach email",
                  description: "Write outreach messaging and benefits overview.",
                  assignee: :rachel_king,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Emphasizing the community benefits."
                    }
                  ]
                },
                %{
                  name: "Secure pilot agreements",
                  description: "Confirm pilot terms with at least two partners.",
                  assignee: :emily_davis,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Localized onboarding experience approved",
              status: :pending,
              tasks: [
                %{
                  name: "Gather visual inspiration references",
                  description: "Collect references for color, typography, and imagery.",
                  assignee: :rachel_king,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :rachel_king,
                      content: "Created a moodboard on Pinterest."
                    },
                    %{
                      author: :olivia_hall,
                      content: "Love the Nordic minimalism direction."
                    }
                  ]
                },
                %{
                  name: "Design theme palette and tokens",
                  description: "Define theme colors and UI tokens for implementation.",
                  assignee: :olivia_hall,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :olivia_hall,
                      content: "Testing accessibility contrast ratios."
                    }
                  ]
                },
                %{
                  name: "Prototype themed landing page",
                  description: "Build a prototype to validate the theme in context.",
                  assignee: :emily_davis,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            }
          ]
        },
        %{
          key: :develop_collaborative_features,
          name: "Ship collaborative docs beta",
          space: :product_space,
          champion: :walter_baker,
          reviewer: :frank_miller,
          contributors: [
            %{person: :walter_baker, responsibility: "Senior Developer"},
            %{person: :diego_ramirez, responsibility: "Product Designer"}
          ],
          start_offset_days: -34,
          due_in_days: 40,
          goal: :enhance_product_functionality,
          description: "This project ships the collaborative docs beta to power users. The team is closing feedback loops on presence, comments, and release notes before rolling the workflow into the wider product.",
          check_in: %{
            status: :on_track,
            content: "Beta testing of the real-time document collaboration feature is going well. We're on track for the full release next month."
          },
          milestones: [
            %{
              title: "Top 3 requested features identified",
              status: :done,
              tasks: [
                %{
                  name: "Analyze top 50 feature requests",
                  description: "Review request data and cluster by theme.",
                  assignee: :walter_baker,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :walter_baker,
                      content: "Real-time editing is by far the most requested feature."
                    },
                    %{
                      author: :frank_miller,
                      content: "Are we seeing this across all plans or just Enterprise?"
                    }
                  ]
                },
                %{
                  name: "Rank requests by usage impact",
                  description: "Score requests by frequency and impact.",
                  assignee: :frank_miller,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :frank_miller,
                      content: "Weighting 'time saved' heavily in the impact score."
                    }
                  ]
                },
                %{
                  name: "Share findings in roadmap review",
                  description: "Present findings to leadership and capture decisions.",
                  assignee: :liam_harris,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Wireframes and user flows approved",
              status: :done,
              tasks: [
                %{
                  name: "Create wireframes for comments flow",
                  description: "Draft wireframes for inline comments and mentions.",
                  assignee: :liam_harris,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :liam_harris,
                      content: "Here are the flows for resolving comments."
                    },
                    %{
                      author: :walter_baker,
                      content: "We need a way to filter resolved comments."
                    }
                  ]
                },
                %{
                  name: "Review flows with design and eng",
                  description: "Walk through flows and capture feedback.",
                  assignee: :frank_miller,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :frank_miller,
                      content: "Engineering is concerned about the realtime sync latency."
                    }
                  ]
                },
                %{
                  name: "Incorporate leadership feedback",
                  description: "Apply feedback and finalize approvals.",
                  assignee: :walter_baker,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "MVP developed and internally tested",
              status: :done,
              tasks: [
                %{
                  name: "Implement realtime presence indicator",
                  description: "Add presence indicators to collaborative sessions.",
                  assignee: :walter_baker,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :walter_baker,
                      content: "Using Phoenix Presence for this."
                    },
                    %{
                      author: :frank_miller,
                      content: "Make sure to handle the disconnect state gracefully."
                    }
                  ]
                },
                %{
                  name: "Build collaborative editing MVP",
                  description: "Deliver the core real-time editing experience.",
                  assignee: :walter_baker,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :walter_baker,
                      content: "Basic OT algorithm is implemented."
                    }
                  ]
                },
                %{
                  name: "Run internal QA regression suite",
                  description: "Test collaboration features across edge cases.",
                  assignee: :frank_miller,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Beta testing completed with power users",
              status: :pending,
              tasks: [
                %{
                  name: "Recruit power users for beta",
                  description: "Invite targeted power users into the beta program.",
                  assignee: :frank_miller,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :frank_miller,
                      content: "Invited 10 power users from the customer advisory board."
                    },
                    %{
                      author: :liam_harris,
                      content: "Let's make sure they sign the NDA."
                    }
                  ]
                },
                %{
                  name: "Collect structured beta feedback",
                  description: "Run surveys and interviews to capture feedback.",
                  assignee: :walter_baker,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :walter_baker,
                      content: "Feedback form is live."
                    }
                  ]
                },
                %{
                  name: "Summarize bug list and wins",
                  description: "Compile issues and positive feedback themes.",
                  assignee: :liam_harris,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            },
            %{
              title: "Final iteration completed",
              status: :pending,
              tasks: [
                %{
                  name: "Address top beta issues",
                  description: "Fix priority issues identified during beta.",
                  assignee: :walter_baker,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium",
                  comments: [
                    %{
                      author: :walter_baker,
                      content: "Fixing the cursor jump issue."
                    },
                    %{
                      author: :frank_miller,
                      content: "This is a blocker for launch."
                    }
                  ]
                },
                %{
                  name: "Finalize docs and release notes",
                  description: "Update documentation and prepare release notes.",
                  assignee: :frank_miller,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small",
                  comments: [
                    %{
                      author: :frank_miller,
                      content: "Drafting the help center article."
                    }
                  ]
                },
                %{
                  name: "Prepare rollout checklist",
                  description: "List rollout steps and owners for launch.",
                  assignee: :liam_harris,
                  status: :canceled,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small",
                  comments: []
                }
              ]
            }
          ]
        },
        %{
          key: :create_process_templates,
          name: "Publish operating playbook templates",
          space: :company_space,
          champion: :quinn_walker,
          reviewer: :bob_williams,
          contributors: [
            %{person: :quinn_walker, responsibility: "Operations Manager"},
            %{person: :karen_martinez, responsibility: "People Operations Lead"}
          ],
          start_offset_days: -12,
          due_in_days: 21,
          goal: :document_core_business_processes,
          description: "This project turns the most repeated company workflows into reusable playbook templates. The team is focusing on onboarding, escalations, and quarterly planning first so managers have something practical to use immediately.",
          check_in: %{
            status: :on_track,
            content: "Template creation is on schedule. We've completed drafts for 3 out of 5 top processes and are gathering feedback."
          },
          milestones: [
            %{
              title: "Top 10 critical processes identified",
              status: :done,
              tasks: [
                %{
                  name: "Audit current SOP library",
                  description: "Review existing SOPs and identify gaps.",
                  assignee: :quinn_walker,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Interview leads for critical processes",
                  description: "Collect input from team leads on key processes.",
                  assignee: :quinn_walker,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Publish prioritized process list",
                  description: "Share the prioritized list with leadership.",
                  assignee: :bob_williams,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Current workflows for top 5 processes mapped",
              status: :done,
              tasks: [
                %{
                  name: "Facilitate mapping workshops",
                  description: "Run workshops to map current workflows.",
                  assignee: :quinn_walker,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Document current-state swimlanes",
                  description: "Create swimlane diagrams for each workflow.",
                  assignee: :quinn_walker,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Validate workflows with teams",
                  description: "Review workflows with stakeholders for accuracy.",
                  assignee: :bob_williams,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Template format approved",
              status: :pending,
              tasks: [
                %{
                  name: "Draft template outline with examples",
                  description: "Create a template outline and sample sections.",
                  assignee: :quinn_walker,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Collect feedback from department heads",
                  description: "Review the template with department heads.",
                  assignee: :bob_williams,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Finalize layout and headings",
                  description: "Confirm the final layout and section headings.",
                  assignee: :quinn_walker,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "First drafts of top 5 templates completed",
              status: :pending,
              tasks: [
                %{
                  name: "Draft onboarding template",
                  description: "Create the onboarding process template.",
                  assignee: :quinn_walker,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Draft customer escalation template",
                  description: "Document escalation steps and owner roles.",
                  assignee: :quinn_walker,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Draft quarterly planning template",
                  description: "Create the template for quarterly planning.",
                  assignee: :bob_williams,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "All 5 process templates finalized",
              status: :pending,
              tasks: [
                %{
                  name: "Run final review meeting",
                  description: "Review drafts and finalize changes.",
                  assignee: :quinn_walker,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Publish templates to resource hub",
                  description: "Upload templates and set permissions.",
                  assignee: :bob_williams,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Announce rollout in company update",
                  description: "Communicate rollout and adoption expectations.",
                  assignee: :bob_williams,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            }
          ]
        },
        %{
          key: :hire_ux_designer,
          name: "Hire a Senior UX Designer",
          space: :people_space,
          champion: :karen_martinez,
          reviewer: :liam_harris,
          contributors: [
            %{person: :karen_martinez, responsibility: "HR Manager"}
          ],
          start_offset_days: -16,
          due_in_days: 29,
          goal: :expand_team_capabilities,
          description: "This project aims to strengthen our product team by hiring a Senior UX Designer. We'll define comprehensive job requirements, conduct a thorough recruitment process, and assess candidates through portfolio reviews and practical design challenges. The new hire will play a crucial role in enhancing our product's user experience and driving user satisfaction. Success will be measured by the successful onboarding of a high-quality candidate who can make immediate contributions to our product development.",
          check_in: %{
            status: :on_track,
            content: "We've narrowed down to 3 top candidates. Design challenge results are due this Friday. On track to make an offer next week."
          },
          milestones: [
            %{
              title: "Job requirements defined",
              status: :done,
              tasks: [
                %{
                  name: "Define UX role responsibilities",
                  description: "Document core responsibilities and expectations.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Align comp band with finance",
                  description: "Confirm compensation band and leveling.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Create portfolio evaluation rubric",
                  description: "Set criteria for assessing portfolios.",
                  assignee: :liam_harris,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Job opening posted on key platforms",
              status: :done,
              tasks: [
                %{
                  name: "Publish job on LinkedIn",
                  description: "Post the role and confirm visibility.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Share opening with design networks",
                  description: "Share the opening in community channels.",
                  assignee: :liam_harris,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Set up applicant tracking pipeline",
                  description: "Configure stages, tags, and notifications.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Initial screening interviews completed",
              status: :done,
              tasks: [
                %{
                  name: "Review top resumes",
                  description: "Screen the top applicants for initial calls.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Conduct first-round calls",
                  description: "Run structured screening interviews.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Summarize candidate scorecards",
                  description: "Collect feedback and summarize scorecards.",
                  assignee: :liam_harris,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Design challenge assigned to top candidates",
              status: :pending,
              tasks: [
                %{
                  name: "Finalize design challenge prompt",
                  description: "Write the prompt and confirm evaluation goals.",
                  assignee: :liam_harris,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Schedule challenge walkthroughs",
                  description: "Coordinate walkthrough calls with candidates.",
                  assignee: :karen_martinez,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Set evaluation rubric for challenge",
                  description: "Define scoring criteria and reviewers.",
                  assignee: :liam_harris,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Final interviews conducted",
              status: :pending,
              tasks: [
                %{
                  name: "Book panel interview slots",
                  description: "Schedule final interviews with the panel.",
                  assignee: :karen_martinez,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Collect final feedback notes",
                  description: "Gather and summarize feedback from interviewers.",
                  assignee: :liam_harris,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Prepare offer approval packet",
                  description: "Compile approvals and compensation details.",
                  assignee: :karen_martinez,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            }
          ]
        },
        %{
          key: :hire_customer_support,
          name: "Hire a Customer Support Specialist",
          space: :people_space,
          champion: :karen_martinez,
          reviewer: :jack_thomas,
          contributors: [
            %{person: :karen_martinez, responsibility: "HR Manager"}
          ],
          start_offset_days: -20,
          due_in_days: 11,
          goal: :expand_team_capabilities,
          description: "We need to expand our customer support team by hiring a specialist with both technical knowledge and strong customer service skills. We'll create a comprehensive job description, conduct targeted recruitment, and assess candidates through role-playing exercises. The new hire will play a crucial role in improving customer satisfaction and retention. Success will be measured by the successful onboarding of a candidate who can effectively address complex customer issues and contribute to product improvement based on customer feedback.",
          check_in: %{
            status: :off_track,
            content: "The candidate pool is thinner than expected and phone screens are slipping. We need to widen sourcing this week or adjust the start date."
          },
          milestones: [
            %{
              title: "Job description created",
              status: :done,
              tasks: [
                %{
                  name: "Draft support role responsibilities",
                  description: "Define daily responsibilities and success metrics.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Define technical skill requirements",
                  description: "Outline required tools knowledge and troubleshooting skills.",
                  assignee: :jack_thomas,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Review JD with support lead",
                  description: "Validate the job description with support leadership.",
                  assignee: :jack_thomas,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Posting on customer service job boards",
              status: :done,
              tasks: [
                %{
                  name: "Publish on Support Driven",
                  description: "Post the role and confirm it is live.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Post to RemoteOK and Indeed",
                  description: "Publish the role on two additional boards.",
                  assignee: :karen_martinez,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Update careers page listing",
                  description: "Ensure the careers page reflects the new opening.",
                  assignee: :jack_thomas,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Initial phone screenings conducted",
              status: :pending,
              tasks: [
                %{
                  name: "Shortlist applicants",
                  description: "Select candidates for phone screenings.",
                  assignee: :karen_martinez,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Schedule phone screens",
                  description: "Coordinate schedules and send invites.",
                  assignee: :karen_martinez,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Capture screening notes",
                  description: "Document outcomes and concerns for each candidate.",
                  assignee: :jack_thomas,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Role-playing exercises performed",
              status: :pending,
              tasks: [
                %{
                  name: "Design support scenario script",
                  description: "Create realistic scenarios for role-play exercises.",
                  assignee: :jack_thomas,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Run role-play sessions",
                  description: "Conduct role-play exercises with candidates.",
                  assignee: :jack_thomas,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Score customer empathy rubric",
                  description: "Evaluate candidates against empathy criteria.",
                  assignee: :jack_thomas,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Top candidate selected and offer extended",
              status: :pending,
              tasks: [
                %{
                  name: "Conduct reference checks",
                  description: "Complete reference checks for the finalist.",
                  assignee: :karen_martinez,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Draft offer letter",
                  description: "Prepare the offer letter and compensation details.",
                  assignee: :karen_martinez,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Align start date with team",
                  description: "Confirm start date and onboarding plan.",
                  assignee: :jack_thomas,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            }
          ]
        },
        %{
          key: :prepare_series_a,
          name: "Prepare Series A investor materials",
          space: :finance_space,
          champion: :martin_smith,
          reviewer: :owner,
          contributors: [
            %{person: :martin_smith, responsibility: "CFO"}
          ],
          start_offset_days: -24,
          due_in_days: 52,
          goal: :ensure_financial_stability,
          description: "This project prepares the investor narrative, financial model, and meeting materials for the Series A process. The team is consolidating operating metrics and testing the story with advisors before outreach starts.",
          check_in: %{
            status: :caution,
            content: "Financial model is taking longer than expected due to complexities in our expansion plans. May need an extra week to finalize projections."
          },
          milestones: [
            %{
              title: "Key metrics and growth data gathered",
              status: :done,
              tasks: [
                %{
                  name: "Collect ARR and churn metrics",
                  description: "Compile ARR, churn, and retention trends.",
                  assignee: :martin_smith,
                  status: :done,
                  due_offset_days: -12,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Gather CAC and LTV analysis",
                  description: "Summarize CAC, LTV, and payback period metrics.",
                  assignee: :martin_smith,
                  status: :done,
                  due_offset_days: -6,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Compile operational KPIs",
                  description: "Aggregate growth, product, and support KPIs.",
                  assignee: :owner,
                  status: :done,
                  due_offset_days: -2,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Financial model developed",
              status: :pending,
              tasks: [
                %{
                  name: "Build 3-year revenue model",
                  description: "Model revenue by plan and cohort assumptions.",
                  assignee: :martin_smith,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Add hiring plan assumptions",
                  description: "Incorporate hiring costs and timing.",
                  assignee: :owner,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Review sensitivity scenarios",
                  description: "Run upside and downside scenarios.",
                  assignee: :martin_smith,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Pitch deck narrative and design created",
              status: :pending,
              tasks: [
                %{
                  name: "Draft deck storyline",
                  description: "Outline the narrative and key proof points.",
                  assignee: :owner,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Create financial slides",
                  description: "Build slides for metrics, model, and runway.",
                  assignee: :martin_smith,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Review deck with CEO",
                  description: "Run a narrative review with leadership.",
                  assignee: :martin_smith,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Pitch rehearsed with advisors",
              status: :pending,
              tasks: [
                %{
                  name: "Schedule advisor rehearsal session",
                  description: "Coordinate a rehearsal with advisors.",
                  assignee: :martin_smith,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Incorporate feedback into deck",
                  description: "Apply feedback and refine the storyline.",
                  assignee: :owner,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Refine Q&A responses",
                  description: "Prepare answers to investor questions.",
                  assignee: :owner,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            },
            %{
              title: "Investor meetings scheduled",
              status: :pending,
              tasks: [
                %{
                  name: "Finalize target investor list",
                  description: "Create the prioritized investor outreach list.",
                  assignee: :owner,
                  status: :in_progress,
                  due_offset_days: -10,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Send intro emails",
                  description: "Send outreach emails and track responses.",
                  assignee: :martin_smith,
                  status: :pending,
                  due_offset_days: -5,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Coordinate calendar availability",
                  description: "Schedule meetings and confirm attendees.",
                  assignee: :martin_smith,
                  status: :pending,
                  due_offset_days: -1,
                  priority: "low",
                  size: "small"
                }
              ]
            }
          ]
        }
      ],
      project_templates: [
        %{
          key: :feature_launch_template,
          name: "New Feature Launch",
          space: :product_space,
          champion: :frank_miller,
          reviewer: :david_brown,
          duration_days: 42,
          description: "Use this template whenever a feature is ready to leave discovery and ship. It covers scope lock, build, and launch communication.",
          contributors: [
            %{person: :walter_baker, responsibility: "Engineering"},
            %{person: :liam_harris, responsibility: "Design"}
          ],
          milestones: [
            %{
              title: "Scope locked",
              due_offset_days: 7,
              tasks: [
                %{
                  name: "Write the problem statement",
                  description: "Describe the customer problem, who it affects, and how we will know the launch worked.",
                  assignee: :frank_miller,
                  due_offset_days: 3,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Agree launch criteria with engineering and design",
                  description: "Confirm the must-have scope, open questions, and what can wait for a follow-up.",
                  assignee: :walter_baker,
                  due_offset_days: 7,
                  priority: "high",
                  size: "medium"
                }
              ]
            },
            %{
              title: "Build complete",
              due_offset_days: 28,
              tasks: [
                %{
                  name: "Implement the agreed scope",
                  description: "Build the feature against the locked scope and keep open questions visible.",
                  assignee: :walter_baker,
                  due_offset_days: 21,
                  priority: "high",
                  size: "large"
                },
                %{
                  name: "Complete design QA and copy review",
                  description: "Check empty states, error cases, and in-product copy before beta.",
                  assignee: :liam_harris,
                  due_offset_days: 28,
                  priority: "medium",
                  size: "medium"
                }
              ]
            },
            %{
              title: "Launch announced",
              due_offset_days: 42,
              tasks: [
                %{
                  name: "Draft release notes and in-app announcement",
                  description: "Write the customer-facing launch copy and share it with marketing.",
                  assignee: :frank_miller,
                  due_offset_days: 35,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Ship to production and confirm monitoring",
                  description: "Release the feature and verify usage and error dashboards are in place.",
                  assignee: :walter_baker,
                  due_offset_days: 42,
                  priority: "high",
                  size: "medium"
                }
              ]
            }
          ],
          discussions: [
            %{
              title: "How to use this launch template",
              author: :frank_miller,
              body: """
              Start a new project from this template when a feature has a clear customer problem and an agreed owner.

              Keep the first milestone tight. If scope is still moving, stay in discovery instead of creating a launch project.

              After launch, leave the project open for one week of monitoring notes, then close it with a short retrospective.
              """
            }
          ],
          documents: [
            %{
              name: "Feature Launch Checklist",
              author: :frank_miller,
              content: """
              Copy this checklist into the project and tick items as you go.

              - Problem statement and success metric
              - Scope locked with engineering and design
              - QA on empty, error, and permission states
              - Release notes and support macros
              - Monitoring and rollback owner
              """
            }
          ]
        },
        %{
          key: :beta_program_template,
          name: "Customer Beta Program",
          space: :product_space,
          champion: :walter_baker,
          reviewer: :frank_miller,
          duration_days: 35,
          description: "A repeatable plan for inviting customers into a beta, collecting feedback, and deciding what ships next.",
          contributors: [
            %{person: :liam_harris, responsibility: "Design"},
            %{person: :olivia_hall, responsibility: "Product"}
          ],
          milestones: [
            %{
              title: "Beta cohort selected",
              due_offset_days: 7,
              tasks: [
                %{
                  name: "Define the beta audience and success questions",
                  description: "Write who should be invited and which questions the beta needs to answer.",
                  assignee: :frank_miller,
                  due_offset_days: 3,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Prepare invites and onboarding notes",
                  description: "Draft the invite, access instructions, and what testers should try first.",
                  assignee: :olivia_hall,
                  due_offset_days: 7,
                  priority: "medium",
                  size: "small"
                }
              ]
            },
            %{
              title: "Feedback collected",
              due_offset_days: 21,
              tasks: [
                %{
                  name: "Run the first feedback session",
                  description: "Schedule sessions, capture notes, and tag issues by severity.",
                  assignee: :walter_baker,
                  due_offset_days: 14,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Cluster feedback into ship, fix, and later",
                  description: "Turn raw notes into a short list the team can act on before general availability.",
                  assignee: :liam_harris,
                  due_offset_days: 21,
                  priority: "medium",
                  size: "medium"
                }
              ]
            },
            %{
              title: "Go or no-go decided",
              due_offset_days: 35,
              tasks: [
                %{
                  name: "Share the beta readout",
                  description: "Present what we learned, what we will change, and what we will not ship yet.",
                  assignee: :frank_miller,
                  due_offset_days: 28,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Close the loop with beta customers",
                  description: "Thank testers and tell them what changed because of their feedback.",
                  assignee: :olivia_hall,
                  due_offset_days: 35,
                  priority: "low",
                  size: "small"
                }
              ]
            }
          ]
        },
        %{
          key: :hiring_sprint_template,
          name: "Role Hiring Sprint",
          space: :people_space,
          champion: :karen_martinez,
          reviewer: :bob_williams,
          duration_days: 35,
          description: "A hiring sprint from role definition through offer. Use it for any full-time role, then swap in the hiring manager and interview panel.",
          contributors: [
            %{person: :liam_harris, responsibility: "Hiring manager"}
          ],
          milestones: [
            %{
              title: "Role and scorecard ready",
              due_offset_days: 7,
              tasks: [
                %{
                  name: "Write the role, level, and must-have skills",
                  description: "Agree the problem this hire will own and the skills that are required on day one.",
                  assignee: :karen_martinez,
                  due_offset_days: 3,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Align compensation band and interview panel",
                  description: "Confirm the band with finance and name who owns each interview.",
                  assignee: :liam_harris,
                  due_offset_days: 7,
                  priority: "medium",
                  size: "small"
                }
              ]
            },
            %{
              title: "Shortlist complete",
              due_offset_days: 21,
              tasks: [
                %{
                  name: "Source and screen the first cohort",
                  description: "Publish the role, reach out to a target list, and complete first screens.",
                  assignee: :karen_martinez,
                  due_offset_days: 14,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Run work-sample interviews",
                  description: "Give finalists a practical exercise and score it against the rubric.",
                  assignee: :liam_harris,
                  due_offset_days: 21,
                  priority: "high",
                  size: "medium"
                }
              ]
            },
            %{
              title: "Offer accepted",
              due_offset_days: 35,
              tasks: [
                %{
                  name: "Debrief and choose a first-choice candidate",
                  description: "Compare scorecards, check references, and decide who to offer.",
                  assignee: :bob_williams,
                  due_offset_days: 28,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Send the offer and plan the first week",
                  description: "Issue the offer and hand a start-date plan to the onboarding template.",
                  assignee: :karen_martinez,
                  due_offset_days: 35,
                  priority: "medium",
                  size: "small"
                }
              ]
            }
          ],
          documents: [
            %{
              name: "Interview Scorecard",
              author: :karen_martinez,
              content: """
              Score each interview on the same four questions.

              - Can they do the work this role owns?
              - Have they done it in a similar environment?
              - How do they communicate trade-offs?
              - Would the hiring manager trust them with this problem in 90 days?

              Use the same notes template for every candidate so the debrief compares like with like.
              """
            }
          ]
        },
        %{
          key: :onboarding_template,
          name: "New Hire Onboarding",
          space: :people_space,
          champion: :karen_martinez,
          reviewer: :bob_williams,
          duration_days: 30,
          description: "The first 30 days for a new teammate: access, introductions, and a first piece of real work.",
          contributors: [
            %{person: :quinn_walker, responsibility: "Operations"}
          ],
          milestones: [
            %{
              title: "Day one ready",
              due_offset_days: 1,
              tasks: [
                %{
                  name: "Provision accounts and tools",
                  description: "Create email, Operately, and the tools this role needs before day one.",
                  assignee: :quinn_walker,
                  due_offset_days: 0,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Send the first-week schedule",
                  description: "Share who they will meet, what to read, and where to find the handbook.",
                  assignee: :karen_martinez,
                  due_offset_days: 1,
                  priority: "medium",
                  size: "small"
                }
              ]
            },
            %{
              title: "First week complete",
              due_offset_days: 7,
              tasks: [
                %{
                  name: "Walk through the company operating cadence",
                  description: "Explain goals, projects, check-ins, and where decisions get written down.",
                  assignee: :bob_williams,
                  due_offset_days: 3,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Assign a first piece of real work",
                  description: "Give the new hire a scoped task with a named reviewer and a due date.",
                  assignee: :karen_martinez,
                  due_offset_days: 7,
                  priority: "high",
                  size: "medium"
                }
              ]
            },
            %{
              title: "30-day check-in held",
              due_offset_days: 30,
              tasks: [
                %{
                  name: "Collect feedback from the manager and new hire",
                  description: "Ask what is working, what is confusing, and what to change in onboarding.",
                  assignee: :karen_martinez,
                  due_offset_days: 28,
                  priority: "medium",
                  size: "small"
                },
                %{
                  name: "Confirm 90-day goals",
                  description: "Write down the outcomes expected by the end of the first quarter.",
                  assignee: :bob_williams,
                  due_offset_days: 30,
                  priority: "high",
                  size: "small"
                }
              ]
            }
          ]
        },
        %{
          key: :campaign_launch_template,
          name: "Campaign Launch",
          space: :marketing_space,
          champion: :emily_davis,
          reviewer: :rachel_king,
          duration_days: 28,
          description: "A campaign from brief through launch and readout. Use it for paid, email, or launch campaigns.",
          contributors: [
            %{person: :noah_lewis, responsibility: "Growth"},
            %{person: :olivia_hall, responsibility: "Product marketing"}
          ],
          milestones: [
            %{
              title: "Brief approved",
              due_offset_days: 5,
              tasks: [
                %{
                  name: "Write the campaign brief",
                  description: "Define the audience, offer, channel mix, and the one metric that means this worked.",
                  assignee: :emily_davis,
                  due_offset_days: 3,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Review the brief with product and sales",
                  description: "Check the promise against the product and the follow-up path for leads.",
                  assignee: :olivia_hall,
                  due_offset_days: 5,
                  priority: "medium",
                  size: "small"
                }
              ]
            },
            %{
              title: "Assets ready",
              due_offset_days: 18,
              tasks: [
                %{
                  name: "Produce creative and landing copy",
                  description: "Create the ads, email, and landing page copy against the approved brief.",
                  assignee: :rachel_king,
                  due_offset_days: 14,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "QA tracking and conversion path",
                  description: "Verify UTMs, events, and the path from click to signup before spend goes live.",
                  assignee: :noah_lewis,
                  due_offset_days: 18,
                  priority: "high",
                  size: "small"
                }
              ]
            },
            %{
              title: "Launch readout shared",
              due_offset_days: 28,
              tasks: [
                %{
                  name: "Launch the campaign",
                  description: "Go live, watch the first 48 hours, and pause anything that is clearly broken.",
                  assignee: :noah_lewis,
                  due_offset_days: 21,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Share results and next tests",
                  description: "Report what worked, what did not, and the next two tests to run.",
                  assignee: :emily_davis,
                  due_offset_days: 28,
                  priority: "medium",
                  size: "small"
                }
              ]
            }
          ],
          discussions: [
            %{
              title: "Campaign brief questions",
              author: :emily_davis,
              body: """
              Before you start a project from this template, answer three questions in the brief:

              1. Who is this for, in a sentence a salesperson would recognize?
              2. What should someone do after they see the campaign?
              3. Which metric will we look at in the readout?

              If those are fuzzy, keep working the brief instead of creating the project.
              """
            }
          ]
        },
        %{
          key: :market_research_template,
          name: "Market Research Cycle",
          space: :marketing_space,
          champion: :paul_young,
          reviewer: :emily_davis,
          duration_days: 30,
          description: "A research cycle for a new segment or region: interviews, synthesis, and a recommendation.",
          contributors: [
            %{person: :rachel_king, responsibility: "Research support"}
          ],
          milestones: [
            %{
              title: "Research questions locked",
              due_offset_days: 5,
              tasks: [
                %{
                  name: "Write the decision this research should inform",
                  description: "State the decision, the audience, and the questions interviews must answer.",
                  assignee: :paul_young,
                  due_offset_days: 3,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Build the interview list and guide",
                  description: "Name who to talk to and the questions that will produce comparable notes.",
                  assignee: :rachel_king,
                  due_offset_days: 5,
                  priority: "medium",
                  size: "small"
                }
              ]
            },
            %{
              title: "Interviews complete",
              due_offset_days: 21,
              tasks: [
                %{
                  name: "Complete the interview set",
                  description: "Run the planned interviews and store notes in the project Docs & Files.",
                  assignee: :paul_young,
                  due_offset_days: 18,
                  priority: "high",
                  size: "large"
                },
                %{
                  name: "Tag themes and contradictions",
                  description: "Cluster what we heard and call out where customers disagree.",
                  assignee: :rachel_king,
                  due_offset_days: 21,
                  priority: "medium",
                  size: "medium"
                }
              ]
            },
            %{
              title: "Recommendation published",
              due_offset_days: 30,
              tasks: [
                %{
                  name: "Write the research readout",
                  description: "Summarize findings, confidence, and the recommended next move.",
                  assignee: :paul_young,
                  due_offset_days: 26,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Review the readout with leadership",
                  description: "Walk through the recommendation and capture the decision in the project.",
                  assignee: :emily_davis,
                  due_offset_days: 30,
                  priority: "medium",
                  size: "small"
                }
              ]
            }
          ]
        },
        %{
          key: :quarterly_close_template,
          name: "Quarterly Financial Close",
          space: :finance_space,
          champion: :martin_smith,
          reviewer: :owner,
          duration_days: 21,
          description: "The quarterly close: books, runway, and a short readout for leadership.",
          contributors: [],
          milestones: [
            %{
              title: "Books closed",
              due_offset_days: 10,
              tasks: [
                %{
                  name: "Complete reconciliations and adjustments",
                  description: "Close the books and flag anything that still needs a decision.",
                  assignee: :martin_smith,
                  due_offset_days: 7,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Refresh the runway and spend model",
                  description: "Update cash, burn, and hiring plans against the closed numbers.",
                  assignee: :martin_smith,
                  due_offset_days: 10,
                  priority: "high",
                  size: "medium"
                }
              ]
            },
            %{
              title: "Leadership readout delivered",
              due_offset_days: 21,
              tasks: [
                %{
                  name: "Draft the quarterly finance memo",
                  description: "Summarize results, runway, risks, and the asks for next quarter.",
                  assignee: :martin_smith,
                  due_offset_days: 16,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Walk leadership through the numbers",
                  description: "Review the memo, capture decisions, and file the final version in Docs & Files.",
                  assignee: :owner,
                  due_offset_days: 21,
                  priority: "medium",
                  size: "small"
                }
              ]
            }
          ],
          links: [
            %{
              name: "Quarterly close workbook",
              author: :martin_smith,
              url: "https://docs.google.com/spreadsheets/d/quarterly-close-workbook",
              type: :google_sheet,
              content: "Starting workbook for reconciliations, runway, and the leadership memo."
            }
          ]
        },
        %{
          key: :quarterly_planning_template,
          name: "Quarterly Planning Cycle",
          space: :company_space,
          champion: :bob_williams,
          reviewer: :owner,
          duration_days: 21,
          description: "Company quarterly planning: review last quarter, set goals, and publish the plan.",
          contributors: [
            %{person: :quinn_walker, responsibility: "Operations"}
          ],
          milestones: [
            %{
              title: "Last quarter reviewed",
              due_offset_days: 7,
              tasks: [
                %{
                  name: "Collect goal and project outcomes",
                  description: "Pull closed work, missed targets, and open risks from each space.",
                  assignee: :quinn_walker,
                  due_offset_days: 4,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Write the company retrospective",
                  description: "Summarize what worked, what slipped, and what we will not repeat.",
                  assignee: :bob_williams,
                  due_offset_days: 7,
                  priority: "medium",
                  size: "small"
                }
              ]
            },
            %{
              title: "Next-quarter goals drafted",
              due_offset_days: 14,
              tasks: [
                %{
                  name: "Propose company and space goals",
                  description: "Draft a small set of goals with owners, timeframes, and targets.",
                  assignee: :bob_williams,
                  due_offset_days: 11,
                  priority: "high",
                  size: "medium"
                },
                %{
                  name: "Pressure-test capacity with space leads",
                  description: "Check that the draft plan fits hiring, budget, and current project load.",
                  assignee: :owner,
                  due_offset_days: 14,
                  priority: "high",
                  size: "small"
                }
              ]
            },
            %{
              title: "Plan published",
              due_offset_days: 21,
              tasks: [
                %{
                  name: "Publish goals and the planning memo",
                  description: "Create or update goals in Operately and share the written plan with the company.",
                  assignee: :bob_williams,
                  due_offset_days: 18,
                  priority: "high",
                  size: "small"
                },
                %{
                  name: "Kick off the first projects of the quarter",
                  description: "Start the work that should be underway in week one, using templates where they exist.",
                  assignee: :quinn_walker,
                  due_offset_days: 21,
                  priority: "medium",
                  size: "small"
                }
              ]
            }
          ],
          documents: [
            %{
              name: "Quarterly Planning Memo",
              author: :bob_williams,
              content: """
              Fill this in before the planning review.

              ## Last quarter
              - Goals hit
              - Goals missed, and why
              - Work we should stop

              ## Next quarter
              - Company goals
              - Space-level bets
              - Capacity and hiring constraints

              Keep the memo short enough to read in ten minutes.
              """
            }
          ]
        }
      ],
      discussions: [
        %{
          key: :market_expansion_update,
          space: :marketing_space,
          author: :emily_davis,
          title: "Market expansion update: enterprise and EU launch",
          content: """
          Quick update on our market expansion efforts. Enterprise interviews are showing a consistent pain around operating cadence, and we now have a clearer shortlist of qualified accounts.

          For the EU launch, we're keeping scope narrow: localized onboarding, support docs, and two customer proof points before we expand beyond the first region.

          Next steps:
          - Finalize the enterprise discovery summary
          - Complete legal review for EU onboarding copy
          - Pick the first two customer stories for regional launch
          """,
          comments: [
            %{
              author: :paul_young,
              content: "The Enterprise tech community has been very receptive during our initial outreach. We should have our full market analysis ready by next week."
            },
            %{
              author: :rachel_king,
              content: "Working with the product team on the International localization. We might need to bring in a local UX consultant to help with cultural nuances."
            }
          ]
        },
        %{
          key: :learning_development_launch,
          space: :people_space,
          author: :karen_martinez,
          title: "Learning & Development Initiative Launch",
          content: """
          I'm thrilled to announce our new Learning & Development initiative! As part of our goal to expand team capabilities, we're introducing structured development plans and learning resources for all team members.

          Program highlights:
          - Personalized development plans aligned with career goals
          - Monthly skill-sharing sessions led by team members
          - Access to online learning platforms and conference opportunities

          75% of the team has already completed their individual development plans, and we're seeing great engagement with the skill-sharing sessions.
          """,
          comments: [
            %{
              author: :grace_wilson,
              content: "The compliance training modules have been particularly helpful. Looking forward to leading a session on regulatory requirements next month."
            },
            %{
              author: :walter_baker,
              content: "Great initiative! The engineering team is especially excited about the conference opportunities."
            }
          ]
        },
        %{
          key: :collaborative_features_beta,
          space: :product_space,
          author: :frank_miller,
          title: "New Collaborative Features Beta Launch",
          content: """
          Excited to announce that we're launching the beta of our new collaborative features next week! The development team has done an amazing job implementing real-time document collaboration, and early internal testing shows promising results.

          Key features in this release:

          - Real-time document editing with conflict resolution
          - Enhanced commenting system
          - New permission management controls

          We'll be rolling this out to our power users first for feedback before the full release next month. Special thanks to Walter and the engineering team for their outstanding work on this initiative.
          """,
          comments: [
            %{
              author: :walter_baker,
              content: "Thanks, Frank! The team is ready to support the beta users and gather feedback. We've set up dedicated monitoring for the real-time sync functionality."
            },
            %{
              author: :david_brown,
              content: "This is a game-changer for our product. Looking forward to seeing how our users leverage these new capabilities."
            },
            %{
              author: :olivia_hall,
              content: "Already getting excited messages from some of our power users who heard about the beta. They're eager to try it out!"
            }
          ]
        },
        %{
          key: :welcome_walter_baker,
          space: :company_space,
          author: :karen_martinez,
          title: "🙌 Team Announcement: Welcoming Walter Baker!",
          content: """
          Hey everyone,

          I’m excited to share that we’re continuing to grow our team and have
          an amazing new addition! Please join me in welcoming Walter Baker, who
          will be joining us as our Lead Software Engineer.

          Walter brings valuable experience building reliable product systems
          and helping engineering teams deliver complex features. He will be a
          key part of our efforts to strengthen the product as we expand and
          onboard new users.

          Here’s a bit more about Walter:

          **Background**: Walter has worked on collaborative software and
          developer platforms, where he specialized in reliable systems and
          practical engineering processes.

          **Specialty**: Walter is skilled in real-time product architecture and
          is passionate about helping teams ship dependable software.

          **Fun fact**: Outside of work, Walter enjoys experimenting with
          developer tools and sharing what he learns with other engineers.

          We’re excited to have Walter onboard and confident he will make a
          great impact as we continue improving our collaborative features and
          engineering practices.

          Looking forward to seeing the great things we’ll accomplish together!

          Welcome aboard, Walter! 🎉
          """
        },
        %{
          key: :quarterly_company_update,
          space: :company_space,
          author: :bob_williams,
          title: "Quarterly Company Update & 2024 Strategic Focus",
          content: """
          As we wrap up another incredible quarter, I wanted to share some key
          updates and our strategic focus areas for 2024. We've made
          significant progress on our scale-up initiatives, growing from 15 to
          18 employees and increasing our ARR to $1.44M. Our process
          documentation project has reached 60% completion, setting us up for
          more efficient onboarding and operations.

          Looking ahead to 2024, we're focusing on three key areas:

          1. Accelerating our market expansion, particularly in European markets
          2. Strengthening our product capabilities through new collaborative features
          3. Building out our core teams, especially in Product and Customer Support

          Thanks to everyone for your continued dedication and hard work!
          """,
          comments: [
            %{
              author: :martin_smith,
              content: """
              Great update, Bob. The financial metrics are trending positively. Looking forward to discussing the Series A preparation in our next leadership meeting.
              """,
            },
            %{
              author: :karen_martinez,
              content: """
              The new documentation is already making a difference in our onboarding process. I've received positive feedback from our recent hires.
              """
            }
          ]
        }
      ],
      documents: [
        %{
          key: :product_development_playbook,
          space: :product_space,
          name: "Product Development Playbook",
          days_ago: 21,
          content: """
          Our guide to building and shipping features that delight customers while maintaining high quality standards.

          ### Overview

          This playbook outlines our product development methodology, from ideation to launch. It serves as the single source of truth for how we build and ship features.

          ### Core Principles

          - User-First: Every feature starts with user needs
          - Data-Driven: Decisions backed by metrics and user feedback
          - Iterative Development: Build, measure, learn, repeat
          - Quality-Focused: Comprehensive testing at every stage

          ### Development Process

          1) Discovery Phase

          - User research and feedback analysis
          - Market and competitor analysis
          - Technical feasibility assessment

          2) Planning Phase

          - Feature specification
          - Success metrics definition
          - Resource allocation

          3) Development Phase

          - Sprint planning and execution
          - Regular progress updates
          - Quality assurance

          4) Launch Phase

          - Beta testing
          - Documentation
          - Marketing coordination
          - Post-launch monitoring
          """,
          edits: [
            %{
              author: :frank_miller,
              days_ago: 7,
              content: """
              Our guide to building and shipping features that delight customers while maintaining high quality standards.

              ### Overview

              This playbook outlines our product development methodology, from ideation to launch. It serves as the single source of truth for how we build and ship features.

              ### Core Principles

              - User-First: Every feature starts with user needs
              - Data-Driven: Decisions backed by metrics and user feedback
              - Iterative Development: Build, measure, learn, repeat
              - Quality-Focused: Comprehensive testing at every stage
              - Safe Rollouts: Use feature flags for gradual releases

              ### Development Process

              1) Discovery Phase

              - User research and feedback analysis
              - Market and competitor analysis
              - Technical feasibility assessment

              2) Planning Phase

              - Feature specification
              - Success metrics definition
              - Resource allocation

              3) Development Phase

              - Sprint planning and execution
              - Regular progress updates
              - Quality assurance
              - Code review standards and deployment checklist

              4) Launch Phase

              - Beta testing
              - Documentation
              - Marketing coordination
              - Post-launch monitoring
              """
            },
            %{
              author: :walter_baker,
              days_ago: 2,
              content: """
              Our guide to building and shipping features that delight customers while maintaining high quality standards.

              ### Overview

              This playbook outlines our product development methodology, from ideation to launch. It serves as the single source of truth for how we build and ship features.

              ### Core Principles

              - User-First: Every feature starts with user needs
              - Data-Driven: Decisions backed by metrics and user feedback
              - Iterative Development: Build, measure, learn, repeat
              - Quality-Focused: Comprehensive testing at every stage
              - Safe Rollouts: Use feature flags for gradual releases

              ### Development Process

              1) Discovery Phase

              - User research and feedback analysis
              - Market and competitor analysis
              - Technical feasibility assessment

              2) Planning Phase

              - Feature specification
              - Success metrics definition
              - Resource allocation

              3) Development Phase

              - Sprint planning and execution
              - Regular progress updates
              - Quality assurance
              - Code review standards and deployment checklist

              4) Launch Phase

              - Beta testing
              - Documentation
              - Marketing coordination
              - Post-launch monitoring
              - Capture meaningful document version history for launch notes
              """
            }
          ],
          comments: [
            %{
              author: :walter_baker,
              content: """
              The development process section has been incredibly helpful for our new team members. I'd suggest adding a subsection about our code review standards and deployment checklist. Also, could we include more details about our feature flagging strategy? It's become a crucial part of how we safely roll out new features.
              """,
            },
            %{
              author: :david_brown,
              content: """
              Agreed with Walter about the code review standards. I'd also love to see a section about our technical debt management strategy and how we prioritize it alongside new feature development. The current sprint planning section could use some real-world examples from our recent collaborative features project.
              """,
            }
          ]
        },
        %{
          key: :brand_voice_guidelines,
          space: :product_space,
          author: :emily_davis,
          name: "Brand Voice Guidelines 2025",
          days_ago: 30,
          content: """
          # Brand Voice Guidelines 2025

          ## Core Pillars
          1. **Clarity**: We speak plainly and avoid jargon.
          2. **Empathy**: We understand our users' challenges.
          3. **Optimism**: We focus on solutions and possibilities.

          ## Do's and Don'ts
          - **Do**: Use active voice, simple words, and direct sentences.
          - **Don't**: Use corporate buzzwords, passive voice, or complex sentence structures.

          ## Tone by Context
          - **Marketing**: Inspiring, bold, confident.
          - **Support**: Helpful, patient, clear.
          - **Product**: Functional, concise, guiding.
          """,
          edits: [
            %{
              author: :rachel_king,
              days_ago: 12,
              content: """
              # Brand Voice Guidelines 2025

              ## Core Pillars
              1. **Clarity**: We speak plainly and avoid jargon.
              2. **Empathy**: We understand our users' challenges.
              3. **Optimism**: We focus on solutions and possibilities.

              ## Do's and Don'ts
              - **Do**: Use active voice, simple words, and direct sentences.
              - **Don't**: Use corporate buzzwords, passive voice, or complex sentence structures.

              ## Tone by Context
              - **Marketing**: Inspiring, bold, confident.
              - **Support**: Helpful, patient, clear.
              - **Product**: Functional, concise, guiding.
              - **Video & webinars**: Warm, conversational, and concrete.
              """
            }
          ],
          comments: []
        },
        %{
          key: :technical_architecture_overview,
          space: :product_space,
          author: :david_brown,
          name: "Technical Architecture Overview",
          days_ago: 45,
          content: """
          A comprehensive overview of our system architecture, tech stack, and infrastructure.

          ### System Components

          - Frontend: React/TypeScript
          - Backend: Elixir/Phoenix
          - Database: PostgreSQL
          - Cache Layer: Redis
          - Message Queue: RabbitMQ

          ### Infrastructure

          - Cloud Provider: AWS
          - Deployment: Docker/Kubernetes
          - CI/CD: Semaphore
          - Monitoring: Grafana
          """,
          edits: [
            %{
              author: :walter_baker,
              days_ago: 20,
              content: """
              A comprehensive overview of our system architecture, tech stack, and infrastructure.

              ### System Components

              - Frontend: React/TypeScript
              - Backend: Elixir/Phoenix
              - Database: PostgreSQL
              - Cache Layer: Redis
              - Message Queue: RabbitMQ
              - Search: OpenSearch for full-text document discovery

              ### Infrastructure

              - Cloud Provider: AWS
              - Deployment: Docker/Kubernetes
              - CI/CD: Semaphore
              - Monitoring: Grafana
              - Observability: OpenTelemetry traces for API latency
              """
            },
            %{
              author: :david_brown,
              days_ago: 5,
              content: """
              A comprehensive overview of our system architecture, tech stack, and infrastructure.

              ### System Components

              - Frontend: React/TypeScript
              - Backend: Elixir/Phoenix
              - Database: PostgreSQL
              - Cache Layer: Redis
              - Message Queue: RabbitMQ
              - Search: OpenSearch for full-text document discovery

              ### Infrastructure

              - Cloud Provider: AWS
              - Deployment: Docker/Kubernetes
              - CI/CD: Semaphore
              - Monitoring: Grafana
              - Observability: OpenTelemetry traces for API latency

              ### Reliability targets

              - API p95 under 300ms for core reads
              - Document sync recovery within 60 seconds after reconnect
              """
            }
          ]
        },
        %{
          key: :brand_guidelines,
          space: :marketing_space,
          author: :emily_davis,
          name: "Brand Guidelines",
          days_ago: 28,
          content: """
          Our comprehensive guide to maintaining consistent brand voice and visual identity.

          ### Brand Voice

          - Professional yet approachable
          - Solutions-oriented
          - Empowering
          - Clear and concise

          ### Visual Elements

          - Color palette
          - Typography
          - Logo usage
          - Image style guide

          ### Content Guidelines

          - Writing style
          - Social media tone
          - Email marketing templates
          - Blog post formats
          """,
          edits: [
            %{
              author: :olivia_hall,
              days_ago: 9,
              content: """
              Our comprehensive guide to maintaining consistent brand voice and visual identity.

              ### Brand Voice

              - Professional yet approachable
              - Solutions-oriented
              - Empowering
              - Clear and concise

              ### Visual Elements

              - Color palette
              - Typography
              - Logo usage
              - Image style guide
              - Motion and animation principles for product marketing

              ### Content Guidelines

              - Writing style
              - Social media tone
              - Email marketing templates
              - Blog post formats
              - Video and webinar presentation standards
              """
            }
          ],
          comments: [
            %{
              author: :rachel_king,
              content: """
              The updated brand voice guidelines have really improved our content consistency. I've noticed our social media engagement has increased by 23% since we implemented these changes. One thing we should consider adding is guidelines for video content, especially with our upcoming product launch videos.
              """,
            },
            %{
              author: :emily_davis,
              content: """
              Excellent point about video content, Rachel. Let's also add guidelines for webinar presentations and virtual events. @olivia_hall - Could you share some insights about how these guidelines have influenced our product marketing materials for the new collaborative features?
              """,
            }
          ]
        },
        %{
          key: :market_expansion_strategy,
          space: :marketing_space,
          author: :paul_young,
          name: "Market Expansion Strategy",
          days_ago: 35,
          content: """
          Detailed analysis and strategy for entering new markets.

          ### Target Markets

          Enterprise Market

          - Market size: €2.8B
          - Key competitors
          - Entry barriers
          - Growth potential

          International Market

          - Market size: €1.5B
          - Cultural considerations
          - Localization requirements
          - Partnership opportunities

          ### Go-to-Market Strategy

          - Localization approach
          - Marketing channels
          - Pricing strategy
          - Partnership model
          """,
          edits: [
            %{
              author: :emily_davis,
              days_ago: 14,
              content: """
              Detailed analysis and strategy for entering new markets.

              ### Target Markets

              Enterprise Market

              - Market size: €2.8B
              - Key competitors
              - Entry barriers
              - Growth potential
              - Priority: mid-market operations teams with existing collaboration spend

              International Market

              - Market size: €1.5B
              - Cultural considerations
              - Localization requirements
              - Partnership opportunities
              - First wave: Germany and France

              ### Go-to-Market Strategy

              - Localization approach
              - Marketing channels
              - Pricing strategy
              - Partnership model
              - Security FAQ for enterprise procurement cycles
              """
            }
          ]
        },
        %{
          key: :employee_handbook,
          space: :people_space,
          author: :karen_martinez,
          name: "Employee Handbook",
          days_ago: 60,
          content: """
          A comprehensive guide to company policies, benefits, and culture.

          ### Company Culture

          - Mission and values
          - Work environment
          - Communication guidelines
          - Remote work policy

          ### Benefits & Policies

          - Health insurance
          - Flexible PTO
          - Professional development
          - Parental leave

          ### Career Development

          - Growth framework
          - Performance reviews
          - Mentorship program
          - Learning resources
          """,
          edits: [
            %{
              author: :owner,
              days_ago: 25,
              content: """
              A comprehensive guide to company policies, benefits, and culture.

              ### Company Culture

              - Mission and values
              - Work environment
              - Communication guidelines
              - Remote work policy
              - Meeting norms and async-first defaults

              ### Benefits & Policies

              - Health insurance
              - Flexible PTO
              - Professional development
              - Parental leave
              - Home office stipend

              ### Career Development

              - Growth framework
              - Performance reviews
              - Mentorship program
              - Learning resources
              """
            },
            %{
              author: :karen_martinez,
              days_ago: 4,
              content: """
              A comprehensive guide to company policies, benefits, and culture.

              ### Company Culture

              - Mission and values
              - Work environment
              - Communication guidelines
              - Remote work policy
              - Meeting norms and async-first defaults

              ### Benefits & Policies

              - Health insurance
              - Flexible PTO
              - Professional development
              - Parental leave
              - Home office stipend

              ### Career Development

              - Growth framework
              - Performance reviews
              - Mentorship program
              - Learning resources
              - Individual development plan templates for managers
              """
            }
          ]
        },
        %{
          key: :onboarding_process_guide,
          space: :people_space,
          author: :karen_martinez,
          name: "Onboarding Process Guide",
          days_ago: 40,
          content: """
          Step-by-step guide for bringing new team members up to speed.

          ### Week 1

          - System access setup
          - Team introductions
          - Tool training
          - Initial assignments

          ### First Month

          - Role-specific training
          - Key stakeholder meetings
          - Project assignments
          - Progress check-ins
          """,
          edits: [
            %{
              author: :karen_martinez,
              days_ago: 11,
              content: """
              Step-by-step guide for bringing new team members up to speed.

              ### Week 1

              - System access setup
              - Team introductions
              - Tool training
              - Initial assignments
              - Buddy assignment and first coffee chat

              ### First Month

              - Role-specific training
              - Key stakeholder meetings
              - Project assignments
              - Progress check-ins
              - Shadow a customer call or support thread
              """
            }
          ]
        },
        %{
          key: :financial_controls_handbook,
          space: :finance_space,
          author: :martin_smith,
          name: "Financial Controls Handbook",
          days_ago: 50,
          content: """
          Comprehensive guide to financial procedures and controls.

          ### Expense Policies

          - Approval processes
          - Reimbursement procedures
          - Corporate card usage
          - Travel expenses

          ### Revenue Recognition

          - Subscription revenue
          - Contract terms
          - Payment processing
          - Reconciliation procedures

          ### Reporting Procedures

          - Monthly close process
          - Board reporting
          - Audit preparation
          - Compliance requirements
          """,
          edits: [
            %{
              author: :martin_smith,
              days_ago: 8,
              content: """
              Comprehensive guide to financial procedures and controls.

              ### Expense Policies

              - Approval processes
              - Reimbursement procedures
              - Corporate card usage
              - Travel expenses
              - Tool and SaaS purchase approvals

              ### Revenue Recognition

              - Subscription revenue
              - Contract terms
              - Payment processing
              - Reconciliation procedures

              ### Reporting Procedures

              - Monthly close process
              - Board reporting
              - Audit preparation
              - Compliance requirements
              - Weekly cash and runway snapshot for leadership
              """
            }
          ]
        },
        %{
          key: :collaborative_docs_beta_plan,
          project: :develop_collaborative_features,
          author: :walter_baker,
          name: "Collaborative Docs Beta Release Plan",
          days_ago: 14,
          content: """
          Plan for rolling out the collaborative docs beta to power users and collecting structured feedback before the wider release.

          ### Beta cohort

          - 12 accounts with active document workflows
          - Weekly office hours with product and engineering
          - Shared Slack channel for fast feedback

          ### Release milestones

          1. Enable presence and inline comments for the beta cohort
          2. Ship release notes template and onboarding checklist
          3. Review adoption metrics and decide on general availability timing
          """,
          edits: [
            %{
              author: :frank_miller,
              days_ago: 3,
              name: "Collaborative Docs Beta Release Plan",
              content: """
              Plan for rolling out the collaborative docs beta to power users and collecting structured feedback before the wider release.

              ### Beta cohort

              - 18 accounts with active document workflows
              - Weekly office hours with product and engineering
              - Shared Slack channel for fast feedback
              - Onboarding checklist for inviting collaborators outside the cohort

              ### Release milestones

              1. Enable presence and inline comments for the beta cohort
              2. Ship release notes template and onboarding checklist
              3. Review adoption metrics and decide on general availability timing
              4. Publish a short changelog for support and customer success
              """
            },
            %{
              author: :walter_baker,
              days_ago: 1,
              content: """
              Plan for rolling out the collaborative docs beta to power users and collecting structured feedback before the wider release.

              ### Beta cohort

              - 18 accounts with active document workflows
              - Weekly office hours with product and engineering
              - Shared Slack channel for fast feedback
              - Onboarding checklist for inviting collaborators outside the cohort

              ### Release milestones

              1. Enable presence and inline comments for the beta cohort
              2. Ship release notes template and onboarding checklist
              3. Review adoption metrics and decide on general availability timing
              4. Publish a short changelog for support and customer success
              5. Walk beta users through Version History and restore in office hours
              """
            }
          ],
          comments: [
            %{
              author: :frank_miller,
              content: """
              Let's make sure the onboarding checklist covers how teams invite collaborators outside the beta cohort.
              """
            }
          ]
        },
        %{
          key: :beta_feedback_summary,
          project: :develop_collaborative_features,
          author: :diego_ramirez,
          name: "Beta Customer Feedback Summary",
          days_ago: 12,
          content: """
          Summary of feedback collected during the collaborative docs beta.

          ### Top themes

          - Real-time presence is the most requested improvement
          - Comment resolution needs clearer status indicators
          - Teams want export options for release notes

          ### Next actions

          - Prioritize resolved-comment filtering in the next sprint
          - Add a lightweight export flow for published docs
          """,
          edits: [
            %{
              author: :walter_baker,
              days_ago: 4,
              content: """
              Summary of feedback collected during the collaborative docs beta.

              ### Top themes

              - Real-time presence is the most requested improvement
              - Comment resolution needs clearer status indicators
              - Teams want export options for release notes
              - Offline recovery still feels fragile for simultaneous edits

              ### Next actions

              - Prioritize resolved-comment filtering in the next sprint
              - Add a lightweight export flow for published docs
              - Add QA scenarios for simultaneous edit conflict resolution
              """
            }
          ]
        },
        %{
          key: :enterprise_research_synthesis,
          project: :conduct_market_research_enterprise,
          author: :paul_young,
          name: "Enterprise Segment Research Synthesis",
          days_ago: 18,
          content: """
          Synthesis of interviews and pipeline data for the enterprise segment validation workstream.

          ### Findings

          - Security review and procurement timelines are the main blockers
          - Teams want clearer admin controls before expanding seat counts
          - Case studies from similar SaaS companies accelerate trust

          ### Recommended next steps

          - Publish a security FAQ for sales calls
          - Package admin controls into a single onboarding guide
          """,
          edits: [
            %{
              author: :emily_davis,
              days_ago: 6,
              content: """
              Synthesis of interviews and pipeline data for the enterprise segment validation workstream.

              ### Findings

              - Security review and procurement timelines are the main blockers
              - Teams want clearer admin controls before expanding seat counts
              - Case studies from similar SaaS companies accelerate trust
              - Buyers ask for SSO and audit logs earlier than expected

              ### Recommended next steps

              - Publish a security FAQ for sales calls
              - Package admin controls into a single onboarding guide
              - Draft SSO readiness FAQ for the next enterprise cohort
              """
            }
          ]
        },
        %{
          key: :collaboration_adoption_playbook,
          goal: :enhance_product_functionality,
          author: :liam_harris,
          name: "Collaboration Feature Adoption Playbook",
          days_ago: 16,
          content: """
          Playbook for driving adoption of new collaboration workflows across customer accounts.

          ### Adoption signals

          - Weekly active collaborators per account
          - Documents with more than one editor in a 7-day window
          - Comment threads resolved within 48 hours

          ### Enablement assets

          - In-app checklist for first collaborative edit
          - Customer success call script for rollout planning
          - Sample workspace template for cross-functional teams
          """,
          edits: [
            %{
              author: :frank_miller,
              days_ago: 5,
              content: """
              Playbook for driving adoption of new collaboration workflows across customer accounts.

              ### Adoption signals

              - Weekly active collaborators per account
              - Documents with more than one editor in a 7-day window
              - Comment threads resolved within 48 hours
              - Version history views after the first published edit

              ### Enablement assets

              - In-app checklist for first collaborative edit
              - Customer success call script for rollout planning
              - Sample workspace template for cross-functional teams
              - Short Loom for restoring a previous document version
              """
            }
          ]
        },
        %{
          key: :self_serve_growth_experiments,
          goal: :accelerate_user_growth,
          author: :emily_davis,
          name: "Self-Serve Growth Experiments Log",
          days_ago: 10,
          content: """
          Running log of experiments supporting self-serve revenue growth.

          ### Active experiments

          - Referral incentive test for annual plans
          - Trial onboarding email sequence refresh
          - Paid search landing page variant for product-led buyers

          ### Learnings

          - Shorter onboarding paths improved trial activation
          - Referral prompts work best after the first completed workflow
          """,
          edits: [
            %{
              author: :emily_davis,
              days_ago: 2,
              content: """
              Running log of experiments supporting self-serve revenue growth.

              ### Active experiments

              - Referral incentive test for annual plans
              - Trial onboarding email sequence refresh
              - Paid search landing page variant for product-led buyers
              - In-product upgrade prompt after first completed workflow

              ### Learnings

              - Shorter onboarding paths improved trial activation
              - Referral prompts work best after the first completed workflow
              - Upgrade prompts convert better when tied to a completed outcome
              """
            }
          ]
        },
        %{
          key: :referral_program_rollout_guide,
          project: :implement_in_app_referral_program,
          author: :olivia_hall,
          name: "Referral Program Rollout Guide",
          days_ago: 15,
          content: """
          Internal guide for launching and supporting the in-app referral program.

          ### Pilot scope

          - 50 accounts with high NPS scores
          - Account credit rewards approved by finance
          - Support macros for common referral questions

          ### Launch checklist

          1. Enable referral CTA in settings and post-onboarding
          2. Verify reward fulfillment workflow with billing
          3. Monitor invite-to-paid conversion daily for the first two weeks
          """,
          edits: [
            %{
              author: :emily_davis,
              days_ago: 3,
              content: """
              Internal guide for launching and supporting the in-app referral program.

              ### Pilot scope

              - 50 accounts with high NPS scores
              - Account credit rewards approved by finance
              - Support macros for common referral questions
              - Escalation path for duplicate invites from the same domain

              ### Launch checklist

              1. Enable referral CTA in settings and post-onboarding
              2. Verify reward fulfillment workflow with billing
              3. Monitor invite-to-paid conversion daily for the first two weeks
              4. Review support macros after the first 100 invites
              """
            }
          ],
          comments: [
            %{
              author: :emily_davis,
              content: """
              Can we add a section on how support should handle duplicate invites from the same domain?
              """
            }
          ]
        },
        %{
          key: :eu_onboarding_localization_notes,
          project: :develop_international_expansion,
          author: :rachel_king,
          name: "EU Onboarding Localization Notes",
          days_ago: 20,
          content: """
          Working notes for the first EU onboarding launch in Germany and France.

          ### Localization priorities

          - Welcome email sequence and in-app onboarding tips
          - Support article links for billing and data residency questions
          - Customer proof points localized for DACH and France

          ### Open items

          - Legal review of GDPR language in trial signup flow
          - Final approval on French microcopy for the first-run checklist
          """,
          edits: [
            %{
              author: :emily_davis,
              days_ago: 7,
              content: """
              Working notes for the first EU onboarding launch in Germany and France.

              ### Localization priorities

              - Welcome email sequence and in-app onboarding tips
              - Support article links for billing and data residency questions
              - Customer proof points localized for DACH and France
              - Pricing page footnotes for VAT-inclusive display

              ### Open items

              - Legal review of GDPR language in trial signup flow
              - Final approval on French microcopy for the first-run checklist
              - Confirm German support hours coverage for launch week
              """
            }
          ]
        },
        %{
          key: :series_a_narrative_draft,
          project: :prepare_series_a,
          author: :martin_smith,
          name: "Series A Narrative Draft",
          days_ago: 22,
          content: """
          Draft investor narrative for the Series A process.

          ### Story pillars

          - Strong product-led growth with improving trial conversion
          - Expanding enterprise pipeline with repeatable onboarding
          - Clear path from collaboration beta to broader platform adoption

          ### Supporting metrics

          - ARR growth and net revenue retention trends
          - CAC payback improvements from paid acquisition work
          - Runway extension plan tied to expansion revenue
          """,
          edits: [
            %{
              author: :owner,
              days_ago: 10,
              content: """
              Draft investor narrative for the Series A process.

              ### Story pillars

              - Strong product-led growth with improving trial conversion
              - Expanding enterprise pipeline with repeatable onboarding
              - Clear path from collaboration beta to broader platform adoption
              - Durable retention once teams collaborate on shared documents

              ### Supporting metrics

              - ARR growth and net revenue retention trends
              - CAC payback improvements from paid acquisition work
              - Runway extension plan tied to expansion revenue
              """
            },
            %{
              author: :martin_smith,
              days_ago: 2,
              content: """
              Draft investor narrative for the Series A process.

              ### Story pillars

              - Strong product-led growth with improving trial conversion
              - Expanding enterprise pipeline with repeatable onboarding
              - Clear path from collaboration beta to broader platform adoption
              - Durable retention once teams collaborate on shared documents

              ### Supporting metrics

              - ARR growth and net revenue retention trends
              - CAC payback improvements from paid acquisition work
              - Runway extension plan tied to expansion revenue
              - Collaboration beta cohort usage as a leading indicator
              """
            }
          ]
        },
        %{
          key: :paid_acquisition_test_log,
          project: :refine_ad_targeting,
          author: :noah_lewis,
          name: "Paid Acquisition Test Log",
          days_ago: 17,
          content: """
          Running log of paid acquisition experiments and audience tests.

          ### Current tests

          - Operations leader lookalike audiences on LinkedIn
          - Founder-led team creative vs. department-head creative
          - Landing page variant with customer proof above the fold

          ### Early results

          - Operations audiences convert at 1.4x the baseline
          - Shorter headlines outperform feature-heavy copy on mobile
          """,
          edits: [
            %{
              author: :rachel_king,
              days_ago: 3,
              content: """
              Running log of paid acquisition experiments and audience tests.

              ### Current tests

              - Operations leader lookalike audiences on LinkedIn
              - Founder-led team creative vs. department-head creative
              - Landing page variant with customer proof above the fold
              - Retargeting sequence for trial starts without an invite

              ### Early results

              - Operations audiences convert at 1.4x the baseline
              - Shorter headlines outperform feature-heavy copy on mobile
              - Retargeting lifts completed onboarding by 12%
              """
            }
          ]
        },
        %{
          key: :process_template_library_spec,
          project: :create_process_templates,
          author: :karen_martinez,
          name: "Process Template Library Spec",
          days_ago: 19,
          content: """
          Specification for the shared process template library rollout.

          ### Template categories

          - Quarterly planning and OKR setup
          - Project kickoff and milestone review
          - Customer onboarding and handoff

          ### Quality bar

          - Each template includes owner, reviewer, and example tasks
          - Templates must be usable without customization for common workflows
          """,
          edits: [
            %{
              author: :bob_williams,
              days_ago: 6,
              content: """
              Specification for the shared process template library rollout.

              ### Template categories

              - Quarterly planning and OKR setup
              - Project kickoff and milestone review
              - Customer onboarding and handoff
              - Incident response and postmortem

              ### Quality bar

              - Each template includes owner, reviewer, and example tasks
              - Templates must be usable without customization for common workflows
              - Every template links to the owning space or goal
              """
            }
          ]
        },
        %{
          key: :ux_designer_interview_scorecard,
          project: :hire_ux_designer,
          author: :diego_ramirez,
          name: "UX Designer Interview Scorecard",
          days_ago: 13,
          content: """
          Scorecard and interview plan for the senior UX designer search.

          ### Evaluation criteria

          - Systems thinking across complex workflows
          - Collaboration with product and engineering in prior roles
          - Portfolio depth in B2B SaaS onboarding and admin experiences

          ### Interview stages

          1. Portfolio review with design and product
          2. Workflow critique using a real Operately scenario
          3. Cross-functional collaboration panel
          """,
          edits: [
            %{
              author: :liam_harris,
              days_ago: 2,
              content: """
              Scorecard and interview plan for the senior UX designer search.

              ### Evaluation criteria

              - Systems thinking across complex workflows
              - Collaboration with product and engineering in prior roles
              - Portfolio depth in B2B SaaS onboarding and admin experiences
              - Comfort designing dense information surfaces like history timelines

              ### Interview stages

              1. Portfolio review with design and product
              2. Workflow critique using a real Operately scenario
              3. Cross-functional collaboration panel
              4. Paid take-home focused on a document comparison layout
              """
            }
          ]
        },
        %{
          key: :market_expansion_playbook,
          goal: :expand_into_new_markets,
          author: :paul_young,
          name: "Market Expansion Playbook",
          days_ago: 24,
          content: """
          Playbook for validating and launching repeatable market segments.

          ### Segment validation checklist

          - Clear buyer persona and budget owner
          - Repeatable sales motion without custom implementation
          - Onboarding path that works without heavy services support

          ### Current focus segments

          - Mid-market operations teams in North America
          - EU product-led growth companies entering their first international market
          """,
          edits: [
            %{
              author: :paul_young,
              days_ago: 8,
              content: """
              Playbook for validating and launching repeatable market segments.

              ### Segment validation checklist

              - Clear buyer persona and budget owner
              - Repeatable sales motion without custom implementation
              - Onboarding path that works without heavy services support
              - Security and admin requirements documented before pilot start

              ### Current focus segments

              - Mid-market operations teams in North America
              - EU product-led growth companies entering their first international market
              """
            }
          ]
        },
        %{
          key: :trial_conversion_optimization_notes,
          goal: :increase_user_acquisition,
          author: :rachel_king,
          name: "Trial Conversion Optimization Notes",
          days_ago: 11,
          content: """
          Notes on improving trial-to-paid conversion across acquisition channels.

          ### Friction points

          - Teams stall after creating their first project
          - Invite flows are unclear for cross-functional onboarding
          - Pricing page visits happen late in the trial window

          ### Experiments in flight

          - Guided first-week checklist in the product
          - Trial extension prompt tied to completed core workflow
          """,
          edits: [
            %{
              author: :noah_lewis,
              days_ago: 1,
              content: """
              Notes on improving trial-to-paid conversion across acquisition channels.

              ### Friction points

              - Teams stall after creating their first project
              - Invite flows are unclear for cross-functional onboarding
              - Pricing page visits happen late in the trial window
              - Empty Docs & Files hubs make workspaces feel unfinished

              ### Experiments in flight

              - Guided first-week checklist in the product
              - Trial extension prompt tied to completed core workflow
              - Seed sample documents with version history for new workspaces
              """
            }
          ]
        },
        %{
          key: :runway_and_revenue_review,
          goal: :ensure_financial_stability,
          author: :martin_smith,
          name: "Runway and Revenue Review",
          days_ago: 9,
          content: """
          Monthly review of runway, MRR growth, and spend controls ahead of Series A.

          ### Current snapshot

          - Runway below target; hiring pace under review
          - MRR trending up but behind the quarterly plan
          - Expansion revenue from annual upgrades offsetting some churn

          ### Actions

          - Tighten discretionary marketing spend until CAC stabilizes
          - Prioritize accounts with expansion potential in customer success outreach
          """,
          edits: [
            %{
              author: :martin_smith,
              days_ago: 1,
              content: """
              Monthly review of runway, MRR growth, and spend controls ahead of Series A.

              ### Current snapshot

              - Runway below target; hiring pace under review
              - MRR trending up but behind the quarterly plan
              - Expansion revenue from annual upgrades offsetting some churn
              - Paid acquisition efficiency improved week over week

              ### Actions

              - Tighten discretionary marketing spend until CAC stabilizes
              - Prioritize accounts with expansion potential in customer success outreach
              - Hold open reqs except for the senior UX designer search
              """
            }
          ]
        },
        %{
          key: :activation_retention_review,
          goal: :improve_product,
          author: :frank_miller,
          name: "Activation and Retention Review",
          days_ago: 14,
          content: """
          Quarterly review of activation and retention drivers across core workflows.

          ### Positive signals

          - Faster time to first completed task after onboarding refresh
          - Lower early churn among teams that invite collaborators in week one

          ### Risks

          - Power users want deeper collaboration features before renewal
          - Admin setup still blocks some mid-market rollouts
          """,
          edits: [
            %{
              author: :liam_harris,
              days_ago: 4,
              content: """
              Quarterly review of activation and retention drivers across core workflows.

              ### Positive signals

              - Faster time to first completed task after onboarding refresh
              - Lower early churn among teams that invite collaborators in week one
              - Documents with version history correlate with higher weekly active editors

              ### Risks

              - Power users want deeper collaboration features before renewal
              - Admin setup still blocks some mid-market rollouts
              """
            }
          ]
        },
        %{
          key: :idp_rollout_guide,
          goal: :expand_team_capabilities,
          author: :grace_wilson,
          name: "Individual Development Plan Rollout Guide",
          days_ago: 26,
          content: """
          Guide for managers rolling out individual development plans across the company.

          ### Rollout phases

          1. Manager training on goal-setting conversations
          2. Template distribution and first draft deadlines
          3. Quarterly check-ins tied to team development goals

          ### Success measures

          - Percentage of team members with approved plans
          - Manager completion of development check-ins each quarter
          """,
          edits: [
            %{
              author: :karen_martinez,
              days_ago: 9,
              content: """
              Guide for managers rolling out individual development plans across the company.

              ### Rollout phases

              1. Manager training on goal-setting conversations
              2. Template distribution and first draft deadlines
              3. Quarterly check-ins tied to team development goals
              4. Peer feedback collected before the second check-in

              ### Success measures

              - Percentage of team members with approved plans
              - Manager completion of development check-ins each quarter
              - Share of plans with at least one stretch skill goal
              """
            }
          ]
        },
        %{
          key: :core_process_documentation_index,
          goal: :document_core_business_processes,
          author: :karen_martinez,
          name: "Core Process Documentation Index",
          days_ago: 27,
          content: """
          Index of priority business processes being documented company-wide.

          ### In progress

          - Customer onboarding and handoff
          - Quarterly planning and goal alignment
          - Incident response and support escalation

          ### Standards

          - Each process doc lists owner, triggers, steps, and tools
          - Review cadence is quarterly unless the workflow changes sooner
          """,
          edits: [
            %{
              author: :bob_williams,
              days_ago: 7,
              content: """
              Index of priority business processes being documented company-wide.

              ### In progress

              - Customer onboarding and handoff
              - Quarterly planning and goal alignment
              - Incident response and support escalation
              - Document version restore and audit review

              ### Standards

              - Each process doc lists owner, triggers, steps, and tools
              - Review cadence is quarterly unless the workflow changes sooner
              - Publish in Docs & Files with at least one revision after peer review
              """
            }
          ]
        },
      ],
      links: [
        %{
          key: :collaboration_wireframes,
          project: :develop_collaborative_features,
          author: :diego_ramirez,
          name: "Collaboration Wireframes",
          url: "https://www.figma.com/file/collaborative-docs-wireframes",
          type: :figma,
          content: "Latest wireframes for comments, presence, and release notes flows."
        },
        %{
          key: :beta_feedback_tracker,
          project: :develop_collaborative_features,
          author: :walter_baker,
          name: "Beta Tester Feedback Tracker",
          url: "https://www.notion.so/beta-feedback-tracker",
          type: :notion,
          content: "Shared tracker for beta issues, requests, and rollout decisions."
        },
        %{
          key: :enterprise_account_scoring,
          project: :conduct_market_research_enterprise,
          author: :paul_young,
          name: "Qualified Account Scoring Matrix",
          url: "https://docs.google.com/spreadsheets/d/enterprise-account-scoring",
          type: :google_sheet,
          content: "Scoring model for ranking enterprise prospects by fit and urgency."
        },
        %{
          key: :feature_adoption_dashboard,
          goal: :enhance_product_functionality,
          author: :liam_harris,
          name: "Feature Adoption Dashboard",
          url: "https://docs.google.com/document/d/collaboration-adoption-dashboard",
          type: :google_doc,
          content: "Weekly dashboard tracking collaboration workflow adoption across beta accounts."
        },
        %{
          key: :pipeline_conversion_tracker,
          goal: :accelerate_user_growth,
          author: :rachel_king,
          name: "Pipeline and Conversion Tracker",
          url: "https://docs.google.com/spreadsheets/d/pipeline-conversion-tracker",
          type: :google_sheet,
          content: "Live view of trial starts, qualified pipeline, and conversion experiments."
        },
        %{
          key: :referral_reward_rules,
          project: :implement_in_app_referral_program,
          author: :olivia_hall,
          name: "Referral Reward Rules",
          url: "https://docs.google.com/document/d/referral-reward-rules",
          type: :google_doc,
          content: "Approved reward structure, eligibility rules, and finance sign-off notes."
        },
        %{
          key: :referral_pilot_dashboard,
          project: :implement_in_app_referral_program,
          author: :emily_davis,
          name: "Referral Pilot Dashboard",
          url: "https://docs.google.com/spreadsheets/d/referral-pilot-metrics",
          type: :google_sheet,
          content: "Daily invite, signup, and paid conversion metrics for the referral pilot."
        },
        %{
          key: :eu_localization_copy_deck,
          project: :develop_international_expansion,
          author: :rachel_king,
          name: "EU Localization Copy Deck",
          url: "https://docs.google.com/presentation/d/eu-onboarding-copy",
          type: :google_slides,
          content: "German and French onboarding copy with legal review comments."
        },
        %{
          key: :series_a_financial_model,
          project: :prepare_series_a,
          author: :martin_smith,
          name: "Series A Financial Model",
          url: "https://docs.google.com/spreadsheets/d/series-a-financial-model",
          type: :google_sheet,
          content: "Three-year revenue, hiring, and runway model for investor conversations."
        },
        %{
          key: :investor_meeting_deck,
          project: :prepare_series_a,
          author: :owner,
          name: "Investor Meeting Deck",
          url: "https://docs.google.com/presentation/d/series-a-investor-deck",
          type: :google_slides,
          content: "Working deck for advisor reviews and initial investor meetings."
        },
        %{
          key: :paid_ads_creative_board,
          project: :refine_ad_targeting,
          author: :rachel_king,
          name: "Paid Ads Creative Board",
          url: "https://www.figma.com/file/paid-acquisition-creative",
          type: :figma,
          content: "Creative variants and audience notes for current acquisition tests."
        },
        %{
          key: :process_template_examples,
          project: :create_process_templates,
          author: :karen_martinez,
          name: "Process Template Examples",
          url: "https://www.notion.so/process-template-examples",
          type: :notion,
          content: "Example templates and usage notes for the shared library rollout."
        },
        %{
          key: :ux_candidate_pipeline,
          project: :hire_ux_designer,
          author: :grace_wilson,
          name: "UX Candidate Pipeline",
          url: "https://airtable.com/ux-designer-pipeline",
          type: :airtable,
          content: "Candidate stages, interview feedback, and reference check status."
        },
        %{
          key: :enterprise_interview_recordings,
          project: :conduct_market_research_enterprise,
          author: :paul_young,
          name: "Enterprise Interview Recordings",
          url: "https://www.dropbox.com/enterprise-interview-recordings",
          type: :dropbox,
          content: "Recorded prospect interviews and annotated notes for the enterprise segment."
        },
        %{
          key: :eu_market_research_folder,
          goal: :expand_into_new_markets,
          author: :paul_young,
          name: "EU Market Research Folder",
          url: "https://www.dropbox.com/eu-market-research",
          type: :dropbox,
          content: "Interview notes, competitor scans, and localization research for EU expansion."
        },
        %{
          key: :conversion_experiment_tracker,
          goal: :increase_user_acquisition,
          author: :rachel_king,
          name: "Conversion Experiment Tracker",
          url: "https://www.notion.so/trial-conversion-experiments",
          type: :notion,
          content: "Experiment backlog, results, and next tests for trial-to-paid conversion."
        },
        %{
          key: :board_metrics_dashboard,
          goal: :ensure_financial_stability,
          author: :martin_smith,
          name: "Board Metrics Dashboard",
          url: "https://docs.google.com/spreadsheets/d/board-metrics-dashboard",
          type: :google_sheet,
          content: "Monthly runway, MRR, and operating metric view for leadership reviews."
        },
        %{
          key: :churn_analysis_doc,
          goal: :improve_product,
          author: :frank_miller,
          name: "Churn Analysis Doc",
          url: "https://docs.google.com/document/d/churn-analysis-q2",
          type: :google_doc,
          content: "Cohort churn patterns and product friction themes from recent exits."
        },
        %{
          key: :idp_template_library,
          goal: :expand_team_capabilities,
          author: :grace_wilson,
          name: "IDP Template Library",
          url: "https://docs.google.com/document/d/idp-template-library",
          type: :google_doc,
          content: "Manager templates and examples for individual development plans."
        },
        %{
          key: :process_docs_backlog,
          goal: :document_core_business_processes,
          author: :karen_martinez,
          name: "Process Docs Backlog",
          url: "https://www.notion.so/process-documentation-backlog",
          type: :notion,
          content: "Prioritized backlog of business processes to document and their owners."
        },
      ]
    }
  end
end
